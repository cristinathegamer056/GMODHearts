-- cl_menu.lua on small panel stubs: the ability screen's button, the command menu look's command, the test tools.
local check = require("lib.check")
local style, hudOn, files, logs, ran, cmds, page = "tt0", true, {}, {}, {}, {}, nil
_G.CLIENT = true
local clock = 0
_G.RealTime = function() return clock end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.CreateClientConVar = function() end
_G.cvars = { AddChangeCallback = function(_, fn) hideHud = fn end } -- luacheck: ignore
_G.hook = { Add = function(_, _, fn) page = fn end }
_G.spawnmenu = { AddToolMenuOption = function(_, _, _, _, _, _, fn) page = fn end }
_G.RunConsoleCommand = function(...)
	ran[#ran + 1] = table.concat({ ... }, " ")
	if (...) == "kh2sora_cmd_style" then style = select(2, ...) end
end
_G.GetConVar = function(n)
	if n == "kh2sora_debug_tools" then return { GetBool = function() return tools end } end
	return { GetInt = function() return n == "kh2sora_feature_hud" and (hudOn and 1 or 0) or 3 end, GetBool = function() return hudOn end,
		GetString = function() return n == "kh2sora_cmd_style" and style or "30" end }
end
_G.file = { Exists = function(p, where) return where == "GAME" and files[p] == true end }
_G.LocalPlayer = function() return { IsAdmin = function() return true end, IsSuperAdmin = function() return true end } end
_G.game = { SinglePlayer = function() return false end }
_G.IsValid = function(e) return e ~= nil end
_G.Color = function(...) return { ... } end
tools, removed = false, 0 -- luacheck: ignore
local drawnText, boxes = {}, 0
_G.TEXT_ALIGN_CENTER = 1
_G.draw = { SimpleText = function(t) drawnText[#drawnText + 1] = t end, RoundedBox = function() boxes = boxes + 1 end }
local preview = true
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return true end,
	CMenuPreview = function() return preview end, ItemsOn = function() return false end, AbilOn = function() return hudOn end }

local made = {}
local function widget(kind)
	local w = { kind = kind, choices = {}, Choices = {}, v = 0 }
	function w:SetValue(v) self.v = v end
	function w:GetValue() return self.v end
	function w:SetChecked(v) self.v = v end
	function w:GetChecked() return self.v end
	function w:IsEditing() return false end
	function w:AddChoice(name, data) self.Choices[#self.Choices + 1] = name; self.choices[#self.choices + 1] = { name, data }; return #self.choices end
	function w:Clear() self.Choices, self.choices = {}, {} end
	function w:SetSortItems(v) self.sort = v end
	function w:ChooseOptionID(i) self.sel = i; self.shown = self.Choices[i]; if self.OnSelect then self:OnSelect(i, self.choices[i][1], self.choices[i][2]) end end
	function w:GetSelected() local c = self.choices[self.sel or 0]; if c then return c[1], c[2] end end
	function w:IsMenuOpen() return false end
	function w:SetText(t) self.text = t end
	function w:GetText() return self.text end
	function w:GetParent() return nil end -- Master's list hides by its row
	function w:SetTall(h) self.tall = h end
	function w:IsEnabled() return self.on ~= false end
	function w:SetEnabled(v) self.on = v end
	function w:SetMouseInputEnabled() end
	made[#made + 1] = w
	return w
end
local panel = {}
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.vgui = { Create = function(k)
	local w = widget(k)
	for _, f in ipairs({ "SetSize", "SetPos", "SetTitle", "Dock", "SetVisible" }) do w[f] = function() end end
	w.Remove = function() removed = removed + 1 end
	w.SetName, w.InvalidateLayout = function(_, n) w.name = n end, function() end
	if k == "ControlPanel" or k == "DForm" then for n, fn in pairs(panel) do w[n] = fn end end
	return w
end }
function panel:ClearControls() end
function panel:CheckBox(l) local w = widget("check"); w.label = l; return w end
function panel:NumSlider(l) local w = widget("slider"); w.label = l; return w end
function panel:ComboBox(l) local w = widget("combo"); w.label = l; return w end
function panel:Help(t) local w = widget("help"); w.text = t; return w end
function panel:Button(l) local w = widget("button"); w.label = l; return w end
function panel:AddItem() end
function panel:InvalidateLayout() end

dofile("addon/kh2sora/lua/kh2sora/cl_menu.lua")
page() -- PopulateToolMenu -> the page's builder
local build = page
local function open()
	made, logs, ran = {}, {}, {}
	build(panel)
	local cb, help, pv
	for i, w in ipairs(made) do
		if w.label == "Look" then cb = w; for j = i, #made do if made[j].kind == "help" and made[j].text ~= "" then help = help or made[j] end; if made[j].kind == "DPanel" then pv = pv or made[j] end end end
	end
	return cb, help, pv
end
local MenuStyle = require("kh2sora.core.menustyle")
local function have(...)
	files = {}
	for _, k in ipairs({ ... }) do files["lua/" .. MenuStyle.rel(k)] = true end
end

check.run("test_cl_menu_abil", function() -- HUD H4: the ability screen's button is greyed while kh2sora_feature_hud is 0
	hudOn = false; open(); local by = {}
	for _, w in ipairs(made) do by[w.label or w] = w end
	local b = by["Choose your abilities"]
	panel:Think(); check.eq(b.on, false, "button grey")
	hudOn = true; panel:Think(); check.eq(b.on, true, "button")
	b.DoClick(); check.eq(ran[1], "kh2sora_abilities menu", "opens the screen over the closing Q menu")
end)

check.run("test_cl_menu_look_command", function() -- the same path for the live file
	have("zz0"); open()
	cmds.kh2sora_menu_cmd_style(nil, nil, { "foo" })
	check.eq(logs[1]:find("ERROR usage: kh2sora_menu_cmd_style <key>: zz0 tt0 tt5", 1, true), 1, logs[1]); check.eq(#ran, 0)
	cmds.kh2sora_menu_cmd_style(nil, nil, { "zz0" }); check.eq(ran[1], "kh2sora_cmd_style zz0"); check.eq(logs[2], "MENU command menu zz0")
end)

check.run("test_cl_menu_dbg_page", function() -- live tests: the page without the Q menu, no mouse
	open(); cmds.kh2sora_dbg_menu_page(nil, nil, { "1" })
	check.eq(logs[1]:find("debug_tools", 1, true) ~= nil, true, "a test tool"); local n = #made
	tools = true; logs = {}; cmds.kh2sora_dbg_menu_page(nil, nil, { "1" })
	check.eq(#made > n + 5, true, "the same page"); check.eq(logs[1], "MENU page shown")
	cmds.kh2sora_dbg_menu_page(nil, nil, { "0" }); check.eq(removed, 1, "gone")
end)

check.run("test_cl_menu_hidehud", function() -- a test tool: nothing without kh2sora_debug_tools
	local h, add = nil, hook.Add
	hook.Add, hook.Remove = function(_, _, fn) h = fn end, function() h = nil end
	tools = false; hideHud(nil, "0", "1"); check.eq(h, nil)
	tools = true; hideHud(nil, "0", "1"); check.eq(h("CHudGMod"), false, "no HUDPaint"); check.eq(h("CHudChat"), nil, "the chat stays")
	hideHud(nil, "1", "0"); check.eq(h, nil, "back"); tools, hook.Add, hook.Remove = false, add, nil
end)

