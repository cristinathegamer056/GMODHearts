-- The GMODHearts page (cl_menu.lua) on small panel stubs: its groups, the host's switches, and settings that do nothing now are
-- grey and say why. (test_cl_menu_look.lua: the Command menu's list; test_keyblade_menu.lua: the Keyblade lists.)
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
	function w:AddChoice(_, d) self.data[#self.data + 1] = d; return #self.data end
	function w:GetSelected() return "", self.data[self.sel] end
	function w:ChooseOptionID(i) self.sel = i; if self.OnSelect then self:OnSelect(i, "", self.data[i]) end end
	all[#all + 1] = w
	return w
end
local function form(page)
	local f = { page = page, InvalidateLayout = function() laid = laid + 1 end, AddItem = function() end, GetParent = function() return nil end }
	function f:SetName(n) self.name = n; all[#all + 1] = { kind = "group", label = n, text = n } end
	function f:Help(t) return widget("help", t, self) end
	function f:Button(t) return widget("button", t, self) end
	function f:NumSlider(t) return widget("slider", t, self) end
	function f:ComboBox(t) return widget("combo", t, self), widget("name", t .. " (name)", self) end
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

check.run("groups, in order; every host setting stands in a group that says so", function()
	set(); open()
	local names = {}
	for _, w in ipairs(all) do if w.kind == "group" then names[#names + 1] = w.label end end
	check.eq(table.concat(names, " | "), "You | Command menu | Music | For the host: features | For the host: Sora | For the host: Drive Forms")
	for _, l in ipairs({ "Dodge Roll level (0 = no roll)", "First Keyblade", "Health for each player (100 = normal)", "Ability Points for each player", "Valor Form: level" }) do
		check.eq(get(l).form.name:find("^For the host") ~= nil, true, l)
	end
	for _, w in ipairs(all) do check.eq(w.text:find("kh2sora_") or w.text:find("HUD") or w.text:find("ConVar"), nil, w.text) end
end)
check.run("one switch per row of the table: it asks the server and then follows the server", function()
	set(); open()
	for _, r in ipairs(HostSet.ROWS) do
		local w = get(r.label)
		check.eq(w.on, true); check.eq(w.v == true, false)
		w:SetChecked(true); check.eq(ran[#ran], "kh2sora_set_feature " .. r.key .. " 1"); check.eq(logs[#logs], "MENU feature " .. r.key .. " 1")
		local n = #ran
		page:Think(); check.eq(w.v, false, "the server said no: the box goes back"); check.eq(#ran, n, "without asking again")
		cv[r.switch] = "1"; page:Think(); check.eq(w.v, true, "switched on elsewhere"); check.eq(#ran, n)
		w:SetChecked(false); check.eq(ran[#ran], "kh2sora_set_feature " .. r.key .. " 0")
	end
end)
check.run("a guest and a plain admin see the switches grey, with the reason", function()
	for _, admin in ipairs({ false, true }) do
		me.admin, me.super = admin, false
		set(ALL_ON); open()
		for _, r in ipairs(HostSet.ROWS) do check.eq(get(r.label).on, false, r.key); check.eq(get(r.label).clickwords, false, "a click on the words does nothing too") end
		check.eq(reason(HostSet.ROWS[1].label), "Only the host or a superadmin can change these.")
		check.eq(get("Dodge Roll level (0 = no roll)").on, admin); check.eq(get("Master Form: level").on, admin)
		check.eq(reason("Valor Form: level"), not admin and "Only the host or an admin can change this." or nil)
		check.eq(get("Become Sora").on, true, "his own"); check.eq(get("Keyblade").on, true); check.eq(get("Look").on, true)
	end
	me.admin, me.super = true, true
end)
check.run("off: grey with the reason, for a guest and for the host; on: usable, no line; live", function()
	local USES = { { "Keyblade", "keyblades" }, { "Look", "hud" }, { "Choose your abilities", "hud" }, { "Choose your items", "items", "kh2sora_feature_hud" },
		{ "Shortcut 1 (Triangle / Y)", "magic" } }
	for _, u in ipairs(USES) do
		me.admin, me.super = false, false
		set(u[3] and { [u[3]] = "1" }); open()
		check.eq(get(u[1]).on, false, u[1]); check.eq(reason(u[1]), "The host has switched this off (" .. HostSet.get(u[2]).label .. ").")
		cv[HostSet.get(u[2]).switch] = "1"; page:Think()
		check.eq(get(u[1]).on, true, u[1]); check.eq(reason(u[1]), nil)
		me.admin, me.super = true, true
		set(); page:Think()
		check.eq(reason(u[1]), '"' .. HostSet.get(u[2]).label .. '" is off (For the host: features).')
	end
end)
check.run("the words and the number of a grey setting stay readable (GMod draws disabled words half see-through: live, g7)", function()
	set(); open()
	check.eq(get("Keyblade (name)").on, true)
	for _, w in ipairs(all) do
		if w.kind == "slider" or w.kind == "check" then check.eq(w.words ~= false, true, w.label) end
		if w.kind == "slider" and w.on == false then check.eq(w.number, true, w.label); check.eq(w.typing, false, w.label .. ": not typed into") end
	end
	set(ALL_ON); page:Think(); check.eq(get("Valor Form: level").typing, true)
end)
check.run("magic: the spells' strength needs Magic, the Magic Points do not (Limit Form uses them too)", function()
	set(); open()
	local l = "Strength of the spells (1 = Fire, 2 = Fira, 3 = Firaga)"
	check.eq(get(l).on, false); check.eq(reason(l), '"Magic" is off (For the host: features).'); check.eq(get("Magic Points for each player").on, true)
	cv.kh2sora_feature_magic = "1"; page:Think(); check.eq(get(l).on, true)
end)
check.run("laid out once per change, not every frame", function()
	set(); open(); page:Think(); laid, shown = 0, 0
	for _ = 1, 5 do page:Think() end
	check.eq(laid, 0); check.eq(shown, 0)
	cv.kh2sora_feature_items = "1"; cv.kh2sora_feature_hud = "1"; page:Think(); local n = laid
	check.eq(n > 0, true); for _ = 1, 5 do page:Think() end; check.eq(laid, n)
end)
check.run("Master's level sets the Aerial Dodge without a form too: usable while that is on", function()
	set({ kh2sora_feature_aerialdodge = "1" }); open()
	check.eq(get("Master Form: level").on, true); check.eq(get("Valor Form: level").on, false)
	local box; for _, w in ipairs(all) do if w.kind == "combo" and w.label == "Second Keyblade" then box = w end end
	check.eq(box.on, false, "his second Keyblade still needs the form")
	me.admin, me.super = false, false; page:Think(); check.eq(get("Master Form: level").on, false, "a guest"); me.admin, me.super = true, true
	check.eq(HostSet.get("aerialdodge").help:find("level 3", 1, true) ~= nil and HostSet.get("aerialdodge").help:find("For the host: Drive Forms", 1, true) ~= nil, true)
end)
check.run("a form's list: the Kingdom Key only while Keyblades is on, also when it is switched with the page open", function()
	local function has00()
		local n = 0
		for _, w in ipairs(all) do if w.kind == "combo" and w.label == "Second Keyblade" then for _, d in ipairs(w.data) do if d == "00" then n = n + 1 end end end end
		return n
	end
	local function think() for _, w in ipairs(all) do if w.Think then w:Think() end end end
	set({ kh2sora_feature_drive = "1", kh2sora_feature_master = "1" }); open(); check.eq(has00(), 0)
	cv.kh2sora_feature_keyblades = "1"; think(); check.eq(has00(), 3); check.eq(#ran, 0)
	cv.kh2sora_feature_keyblades = "0"; think(); check.eq(has00(), 0); check.eq(#ran, 0, "asks for nothing")
end)
check.run("what is remembered, in the page's words", function()
	set(); open()
	local t = {}; for _, w in ipairs(all) do t[#t + 1] = w.text end; t = table.concat(t, " ")
	check.eq(t:find("What the host switches here is remembered", 1, true) ~= nil, true)
	check.eq(t:find("go back to the start", 1, true), nil)
end)
check.run("host's settings of a feature that is off; a form names the switch it misses", function()
	set({ kh2sora_feature_drive = "1" }); open()
	check.eq(get("Bars of the Drive gauge").on, true); check.eq(get("Valor Form: level").on, true); check.eq(get("Master Form: level").on, false)
	check.eq(reason("Master Form: level"):find('"Master Form" is off', 1, true), 1)
	for _, l in ipairs({ "First Keyblade", "Everyone holds that Keyblade", "Ability Points for each player", "Uses of an item slot per life" }) do
		check.eq(get(l).on, false, l); check.eq(reason(l) ~= nil, true, l)
	end
	set(ALL_ON); page:Think()
	for _, w in ipairs(all) do if w.on ~= nil then check.eq(w.on, true, w.label) end end
end)
check.run("the host's one Keyblade for everyone: the player's own list is grey and says so", function()
	set({ kh2sora_feature_keyblades = "1", kh2sora_keyblade_lock = "1" }); open()
	check.eq(get("Keyblade").on, false); check.eq(reason("Keyblade"), "The host gives everyone the same Keyblade.")
end)
check.run("a form's second Keyblade follows the server and asks for a change", function()
	set(ALL_ON); open()
	local boxes = {}
	for _, w in ipairs(all) do if w.kind == "combo" and w.label == "Second Keyblade" then boxes[#boxes + 1] = w end end
	local m = boxes[2] -- Master's (Valor, Master, Final)
	check.eq(select(2, m:GetSelected()), "10"); cv.kh2sora_master_keyblade = "20"; m:Think(); check.eq(select(2, m:GetSelected()), "20")
	check.eq(#ran, 0)
	for i, d in ipairs(m.data) do if d == "10" then m:ChooseOptionID(i) end end
	check.eq(ran[#ran], "kh2sora_set_form_keyblade master 10")
end)
check.run("opening and following ask for nothing; GMod's own Think of the page still runs; two pages live side by side", function()
	set(); open(); slid = 0; page:Think(); check.eq(slid, 1); check.eq(#ran, 0)
	local a, first = page, get("Look")
	open(); cv.kh2sora_feature_hud = "1"; a:Think(); check.eq(first.on, true, "the Q menu's page still follows")
	build(a); slid = 0; a:Think(); check.eq(slid, 1, "built again: not run twice")
end)
check.run("the command for tests takes the same path and the same words only", function()
	set(); open()
	cmds.kh2sora_menu_feature(nil, nil, { "sv_cheats", "1" }); check.eq(#ran, 0); check.eq(logs[1], "ERROR usage: kh2sora_menu_feature <key> 0|1")
	cmds.kh2sora_menu_feature(nil, nil, { "drive", "1" }); check.eq(ran[1], "kh2sora_set_feature drive 1")
end)
