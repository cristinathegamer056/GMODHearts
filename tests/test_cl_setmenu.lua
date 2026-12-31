-- cl_setmenu.lua (the settings screen) with cl_abilmenu.lua, which reads the pad for both, under small GMod stubs: opening, pad, keys,
-- mouse, search, sending, closing, drawing with and without KH2's pictures. KH2SORA_HUD_GEN / SHOT as in test_cl_abilmenu.lua.
local check = require("lib.check")
local S = require("lib.abil_stub")(os.getenv("KH2SORA_HUD_GEN") or "tests/fixtures/hud_fake.lua")
local K, cvars, cmds, me, ran = KH2Sora, S.cvars, S.cmds, S.me, S.ran
local PAD = { up = 0x1000, down = 0x2000, left = 0x4000, right = 0x8000, l1 = 0x10, r1 = 0x20, cross = 1, circle = 2, square = 4, tri = 8, options = 0x100 }
local HostSet, Forms = require("kh2sora.core.hostset"), require("kh2sora.core.forms")

-- what this screen needs beside the ability screen's stubs
local START = { kh2sora_hp_max = 100, kh2sora_keyblade = "00", kh2sora_my_keyblade = "", kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure", kh2sora_layout = "jp",
	kh2sora_standin_model = "models/player/kleiner.mdl", kh2sora_stance_range = 12, kh2sora_test_plainmenu = 0, kh2sora_crown = 0 }
for _, r in ipairs(HostSet.ROWS) do START[r.switch] = 1 end
for _, r in ipairs(HostSet.SETTINGS) do START[r.cvar] = START[r.cvar] or r.lo or "30" end
local cv0 = GetConVar
_G.GetConVar = function(n) local c = cv0(n); c.GetDefault = function() return tostring(START[n] or 0) end; return c end
_G.CreateClientConVar = _G.GetConVar
me.admin = true
function me:IsAdmin() return self.admin end
function me:IsSuperAdmin() return self.admin end
_G.game = { SinglePlayer = function() return false end, GetMap = function() return "gm_construct" end }
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.TEXT_ALIGN_CENTER = 1
for i, k in ipairs({ "KEY_LEFT", "KEY_RIGHT", "KEY_A", "KEY_D", "KEY_F", "KEY_TAB" }) do _G[k] = 50 + i end
local words = {}
_G.draw = { NoTexture = function() end, SimpleText = function(t) words[#words + 1] = t end, RoundedBox = function() end }
surface.GetTextSize = function(t) return #t * 14, 30 end
surface.CreateFont = function() end
player_manager = { AllValidModels = function() return { kleiner = "models/player/kleiner.mdl", alyx = "models/player/alyx.mdl", sora = "models/kh2sora/x.mdl" } end }
local focus, big = nil, nil
_G.vgui.Create = function(kind)
	local p = { kind = kind, text = "" }
	for _, f in ipairs({ "SetPos", "MakePopup", "SetPaintBackground", "SetUpdateOnType", "SetMouseInputEnabled", "MouseCapture" }) do p[f] = function() end end
	function p:SetSize(w, h) self.w, self.h = w, h end
	function p:Remove() self.removed = true end
	function p:RequestFocus() focus = self end
	function p:HasFocus() return focus == self end
	function p:SetText(t) self.text = t end
	function p:SetVisible(v) self.vis = v end
	function p:Type(t) self.text = t; self:OnValueChange(t) end
	if kind == "EditablePanel" then S.panel, big = p, p elseif kind == "DTextEntry" then S.entry = p end
	return p
end
K.KbPickList = function()
	local o = {}
	for i, r in ipairs(Forms.KEYBLADES) do o[i] = { set = r.set, name = r.name, str = r.str, mag = 1 } end
	return o
end
K.KbOn = function() return true end
K.HeldKeyblade = function() return "00" end
local testSet
_G.cvars = { AddChangeCallback = function(n, fn) if n == "kh2sora_test_settings" then testSet = fn end end }
string.Explode = string.Explode or function(_, s) local o = {}; for w in s:gmatch("%S+") do o[#o + 1] = w end; return o end
dofile("addon/kh2sora/lua/kh2sora/cl_setmenu.lua")
local ui = K.SetPage

local function press(b) S.pad.buttons = b; S.frame(); S.pad.buttons = 0; S.frame() end
local function key(k) S.panel:OnKeyCodePressed(_G["KEY_" .. k]); S.frame() end
local function open() cmds.kh2sora_settings(me, nil, {}); S.frame() end
local function fresh()
	if K.SetMenuOpen() then cmds.kh2sora_settings(me, nil, {}) end
	if K.AbilMenuOpen() then cmds.kh2sora_abilities(me, nil, {}) end
	for k, v in pairs(START) do cvars[k] = v end
	me.alive, me.mode, me.sora, me.admin, me.nw = true, "idle", true, true, "163=1,158=1"
	S.gameui, S.cursor, focus = nil, nil, nil
	S.pad.buttons, S.pad.lx, S.pad.ly = 0, 0, 0
	S.frame(3); S.clear()
end
local function go(id) -- its page, the cursor on it
	for _, r in ipairs(ui.rows) do
		if r.id == id then
			for c, cat in ipairs(require("kh2sora.core.setmenu").CATS) do if cat.key == r.cat then ui.st.cat = c end end
			local n = 0
			for _, o in ipairs(ui.rows) do
				if o.cat == r.cat and require("kh2sora.core.setmenu").there(o, K.SetMenuEnv) then n = n + 1 end
				if o == r then ui.st.cur = n; return S.frame() end
			end
		end
	end
	error("no row " .. id)
end
local function spot(what) -- the middle of a place on the page
	for _, h in ipairs(ui.hot) do if what(h) then return (h.x0 + h.x1) / 2, (h.y0 + h.y1) / 2, h end end
	error("not on the page")
end
local function click(x, y) S.mouse(x, y); S.panel:OnCursorMoved(); S.panel:OnMousePressed(MOUSE_LEFT); S.panel:OnMouseReleased(); S.frame() end

check.run("OPTIONS: a short press = the ability screen on letting go, held = the settings", function()
	fresh(); S.pad.buttons = PAD.options; S.frame(5); check.eq(K.AbilMenuOpen(), false, "not yet"); S.pad.buttons = 0; S.frame()
	check.eq(S.seen("ABIL screen open src=pad"), true, "short"); check.eq(K.SetMenuOpen(), false); press(PAD.options); check.eq(K.AbilMenuOpen(), false, "closed")
	S.clear(); S.pad.buttons = PAD.options; S.frame(40); check.eq(K.SetMenuOpen(), true, "held"); check.eq(S.seen("SETTINGS open src=pad"), true); check.eq(S.seen("ABIL screen open"), false)
	S.frame(60); check.eq(K.SetMenuOpen(), true, "still held: stays"); S.pad.buttons = 0; S.frame(3); check.eq(K.SetMenuOpen(), true, "let go: stays"); check.eq(S.seen("ABIL screen open"), false)
	check.eq(K.AbilMenuOpen(), true, "the HUD and the game see a page over the screen"); check.eq(K.Pad.Read().buttons, 0)
	press(PAD.options); check.eq(K.SetMenuOpen(), false, "OPTIONS closes"); S.frame(50); check.eq(K.AbilMenuOpen(), false, "and opens nothing")
end)

check.run("L1 + View (cl_pad.lua, no controller module): opens the settings, closes nothing; from there to the abilities with the pad alone", function()
	local M = require("kh2sora.core.setmenu")
	fresh(); K.SetMenuPad(); S.frame(); check.eq(K.SetMenuOpen(), true); check.eq(S.seen("SETTINGS open src=pad"), true)
	K.SetMenuPad(); S.frame(); check.eq(K.SetMenuOpen(), true, "again: stays")
	local on = false
	for _ = 1, 8 do
		for _ = 1, 30 do
			local r = M.list(ui.st, ui.rows, K.SetMenuEnv)[ui.st.cur]
			if r and r.id == "abilities" then on = true break end
			press(PAD.down)
		end
		if on then break end
		press(PAD.r1)
	end
	check.eq(on, true, "the row is reached with R1 and the D-pad"); S.clear(); press(PAD.circle); check.eq(ran[1], "kh2sora_abilities menu"); check.eq(K.SetMenuOpen(), false, "the settings are out of the way")
	cmds.kh2sora_abilities(me, nil, { "menu" }); S.frame(); check.eq(K.AbilMenuOpen(), true); K.SetMenuPad(); S.frame(); check.eq(K.SetMenuOpen(), false, "over the ability screen: nothing")
	press(PAD.cross); check.eq(K.AbilMenuOpen(), false, "back out with the pad")
	fresh(); S.gameui = true; K.SetMenuPad(); check.eq(K.SetMenuOpen(), false, "not over Garry's Mod's menu"); S.gameui = nil; S.cursor = true; K.SetMenuPad(); check.eq(K.SetMenuOpen(), false, "nor the chat")
end)

check.run("opens as no Sora, dead, and with KH2's screen off", function()
	for _, f in ipairs({ function() me.sora = false end, function() me.alive = false end, function() cvars.kh2sora_feature_hud = 0 end }) do
		fresh(); f(); S.frame(); S.pad.buttons = PAD.options; S.frame(40); S.pad.buttons = 0; S.frame(); check.eq(K.SetMenuOpen(), true); S.paint()
		press(PAD.tri); check.eq(K.SetMenuOpen(), false, "Triangle closes"); check.eq(K.PadGate.latch, 0, "the pad is the game's again")
	end
	fresh(); S.cursor = true; open(); check.eq(K.SetMenuOpen(), false, "not over the chat"); check.eq(S.seen("SETTINGS refused why=cursor"), true)
	cmds.kh2sora_settings(me, nil, { "menu" }); check.eq(K.SetMenuOpen(), true, "the Utilities page's button"); check.eq(ran[1], "-menu")
end)

check.run("pad: pages, rows, switches; the press that closes is not the game's", function()
	fresh(); open(); check.eq(ui.st.cat, 1); press(PAD.r1); check.eq(ui.st.cat, 2); press(PAD.l1); press(PAD.l1); check.eq(ui.st.cat, 8); press(PAD.r1)
	for _ = 1, 5 do press(PAD.down) end; check.eq(ui.st.cur, 6); S.clear(); press(PAD.circle); check.eq(ran[1], "kh2sora_crown 1")
	S.pad.ly = -1; S.frame(); check.eq(ui.st.cur, 7, "the stick"); S.pad.ly = 0; S.frame()
	S.pad.buttons = PAD.cross; S.frame(); check.eq(K.SetMenuOpen(), false, "Cross goes back"); check.eq(K.Pad.Read().buttons, 0, "held: no jump"); S.pad.buttons = 0; S.frame()
	cvars.kh2sora_layout = "west"; open(); go("crown"); S.clear(); press(PAD.cross); check.eq(#ran, 1, "Western: Cross chooses"); press(PAD.circle); check.eq(K.SetMenuOpen(), false)
end)

check.run("a slider: shown at once, sent once when it stands still; held long = ten at once", function()
	fresh(); open(); go("hp"); S.clear()
	for _ = 1, 3 do press(PAD.right) end
	check.eq(ui.st.pend.v, 103); check.eq(#ran, 0, "not yet"); S.frame(26); check.eq(table.concat(ran, "|"), "kh2sora_menu_hp_max 103")
	cvars.kh2sora_hp_max = 103; S.frame(2); check.eq(ui.st.pend, nil, "the server has it")
	press(PAD.right); S.frame(26); S.frame(120); check.eq(ui.st.pend, nil, "the server said no: the old value again")
	S.clear(); S.pad.buttons = PAD.right; S.frame(200); S.pad.buttons = 0; check.eq(ui.st.pend.v > 160, true, "fast"); cmds.kh2sora_settings(me, nil, {}); check.eq(#ran, 1, "closing sends what waits")
end)

check.run("every page is drawn with Roxas in the build (the user's error, 2026-12-19) and without him", function()
	local had = K.HasFile
	for _, there in ipairs({ true, false }) do
		K.HasFile = function() return there end
		fresh(); open(); S.frame(); S.paint()
		for c = 1, #require("kh2sora.core.setmenu").CATS do ui.st.cat, ui.st.cur, ui.st.first = c, 1, 1; S.frame(); S.paint() end
		go("character"); S.paint(); press(PAD.circle)
		if there then
			check.eq(ui.st.drop ~= nil, true, "his list opens"); S.paint(); press(PAD.down); S.paint(); S.clear(); press(PAD.circle)
			check.eq(ran[1], "kh2sora_character roxas"); S.paint()
		end
	end
	K.HasFile = had
end)

check.run("Costume: this build is asked only while the switch is on; the row is drawn and sends the player's own setting", function()
	local had, asked = K.HasFile, 0
	K.HasFile = function() return true end
	K.CostumesBuilt = function() asked = asked + 1; return { nm = true, xm = false, tr = true, wi = true } end
	cvars.kh2sora_feature_costumes = 0; fresh(); cvars.kh2sora_feature_costumes = 0; open(); S.frame(); S.paint(); check.eq(asked, 0); check.eq(K.SetMenuEnv.costumes, nil)
	fresh(); cvars.kh2sora_feature_costumes, cvars.kh2sora_costume, cvars.kh2sora_character = 1, "none", "sora"; open(); S.frame(); S.paint(); S.frame(); check.eq(asked, 1)
	K.SetMenuEnv.costumes, cvars.kh2sora_feature_costumes = nil, "1.0"; S.frame(); check.eq(asked, 2, "1.0 is on too"); cvars.kh2sora_feature_costumes = 1
	go("costume"); S.paint(); press(PAD.circle); check.eq(#ui.st.drop.options, 11); check.eq(ui.st.drop.options[3].grey, true); S.paint(); press(PAD.down); S.clear(); press(PAD.circle); S.paint()
	check.eq(ran[1], "kh2sora_costume nm")
	cvars.kh2sora_feature_costumes, K.CostumesBuilt, K.SetMenuEnv.costumes, K.HasFile = 0, nil, nil, had
end)

check.run("a list opens, shows KH2's 24 Keyblades and sends the chosen one", function()
	fresh(); open(); go("keyblade"); press(PAD.circle); check.eq(#ui.st.drop.options, 24); S.paint(); press(PAD.down); S.clear(); press(PAD.circle)
	check.eq(ran[1], "kh2sora_menu_keyblade " .. Forms.KEYBLADES[2].set); check.eq(ui.st.drop, nil)
end)

check.run("buttons that lead to another screen close this one first", function()
	fresh(); open(); go("abilities"); S.clear(); press(PAD.circle); check.eq(K.SetMenuOpen(), false); check.eq(ran[1], "kh2sora_abilities menu")
end)

check.run("keys and search", function()
	fresh(); open(); key("E"); check.eq(ui.st.cat, 2); key("Q"); S.keys[KEY_DOWN] = true; S.frame(); S.keys[KEY_DOWN] = nil; S.frame(); check.eq(ui.st.cur, 2)
	key("TAB"); check.eq(S.entry:HasFocus(), true); S.entry:Type("lock-on"); S.frame(); check.eq(ui.st.query, "lock-on"); S.paint()
	check.eq(#ui.hot > 0, true); S.keys[KEY_S] = true; S.frame(2); check.eq(ui.st.cur, 1, "letters typed do not move the cursor"); S.keys[KEY_S] = nil; S.frame()
	check.eq(S.hooks["OnPauseMenuShow/kh2sora_setmenu"](), false, "Esc"); check.eq(S.entry:HasFocus(), false, "first out of the box"); S.frame(); check.eq(ui.st.query, "lock-on")
	key("BACKSPACE"); check.eq(ui.st.query, "", "then the search is cleared"); check.eq(S.entry.text, ""); S.hooks["OnPauseMenuShow/kh2sora_setmenu"](); S.frame(); check.eq(K.SetMenuOpen(), false)
	check.eq(S.hooks["OnPauseMenuShow/kh2sora_setmenu"](), nil, "closed: GMod's own menu")
end)

check.run("mouse: pages, switches, dragging, lists, reset asks first, right click = back", function()
	fresh(); open(); S.paint()
	local x, y = spot(function(h) return h.ev == "cat" and h.arg == 6 end); click(x, y); check.eq(ui.st.cat, 6); S.paint()
	local _, hy, h = spot(function(p) return p.row and p.row.id == "hp" end)
	S.clear(); S.mouse(h.bar0 + (h.bar1 - h.bar0) / 2, hy); S.panel:OnMousePressed(MOUSE_LEFT); S.frame(30); check.eq(#ran, 0, "nothing while it is dragged")
	S.mouse(h.bar1 + 500, hy + 300); S.panel:OnCursorMoved(); S.frame(); check.eq(ui.st.pend.v, 999); S.panel:OnMouseReleased(); S.frame(26); check.eq(table.concat(ran, "|"), "kh2sora_menu_hp_max 999")
	cvars.kh2sora_hp_max = 999; S.frame(2); S.paint(); S.clear(); x, y = spot(function(p) return p.ev == "reset" end); click(x, y); check.eq(#ran, 0, "asks"); S.paint(); click(x, y)
	check.eq(ran[1], "kh2sora_menu_hp_max 100"); check.eq(S.seen("SETTINGS reset play 1"), true)
	ui.st.cat, ui.st.cur = 1, 1; S.frame(); S.paint(); x, y = spot(function(p) return p.row and p.row.id == "keyblade" end); click(x, y); check.eq(ui.st.drop ~= nil, true); S.paint()
	x, y = spot(function(p) return p.drop == 3 end); S.clear(); click(x, y); check.eq(ran[1], "kh2sora_menu_keyblade " .. Forms.KEYBLADES[3].set)
	S.paint(); S.mouse(5, 5); S.panel:OnMousePressed(MOUSE_LEFT); S.frame(); check.eq(K.SetMenuOpen(), true, "beside everything: nothing"); S.panel:OnMousePressed(MOUSE_RIGHT); S.frame(); check.eq(K.SetMenuOpen(), false)
end)

check.run("a guest: the host's pages are grey, nothing is sent", function()
	fresh(); me.admin = false; open(); go("hp"); S.clear(); press(PAD.right); S.frame(30); check.eq(#ran, 0); check.eq(S.sound(), "error"); S.paint()
	for _, h in ipairs(ui.hot) do check.eq(h.ev ~= "reset", true, "no reset either") end
	go("feature_hud"); press(PAD.circle); check.eq(#ran, 0); go("crown"); press(PAD.circle); check.eq(ran[1], "kh2sora_crown 1", "his own")
end)

check.run("the live tests' way to a guest's screen: only with the debug tools", function()
	fresh(); cvars.kh2sora_debug_tools = 0; testSet(nil, "0", "play 3"); check.eq(K.SetMenuOpen(), false); cvars.kh2sora_debug_tools = 1
	testSet(nil, "0", "1 6 confirm"); check.eq(K.SetMenuOpen(), true); S.clear(); S.frame(); check.eq(ran[1], "kh2sora_crown 1"); testSet(nil, "", "0"); check.eq(K.SetMenuOpen(), false); cvars.kh2sora_debug_tools = 0
end)

check.run("a drag moves only the slider it began on, whatever else is pressed", function()
	for _, w in ipairs({ { 7, "kh2sora_drive_max", "kh2sora_menu_drive_max" }, { 6, "kh2sora_hp_max", "kh2sora_menu_hp_max" } }) do
		fresh(); open(); ui.st.cat = w[1]; S.frame(); S.paint()
		local _, y, h = spot(function(p) return p.row and p.row.cvar == w[2] end)
		S.clear(); S.mouse(h.bar0 + (h.bar1 - h.bar0) * 0.5, y); S.panel:OnMousePressed(MOUSE_LEFT); S.frame(); local cur = ui.st.cur
		S.panel:OnMouseWheeled(-2); S.keys[KEY_S] = true; S.frame(); S.keys[KEY_S] = nil
		for i = 1, 6 do S.mouse(h.bar0 + (h.bar1 - h.bar0) * (0.5 + i * 0.05), y); S.panel:OnCursorMoved(); S.frame() end
		key("E"); key("R"); key("R"); check.eq(ui.st.cat, w[1]); check.eq(ui.st.cur, cur, "the cursor stays"); check.eq(#ran, 0)
		S.panel:OnMouseReleased(); S.frame(30); check.eq(#ran, 1, table.concat(ran, "|")); check.eq(ran[1]:find(w[3], 1, true), 1, ran[1])
	end
end)

check.run("reset wins over a slider's value that still waits, or that the server has not answered", function()
	fresh(); open(); go("hp"); S.clear(); press(PAD.right); press(PAD.square); press(PAD.square); S.frame(40); check.eq(#ran, 0, "never sent: nothing to undo"); check.eq(ui.st.pend, nil)
	go("hp"); press(PAD.right); S.frame(30); check.eq(ran[1], "kh2sora_menu_hp_max 101"); press(PAD.square); press(PAD.square); S.frame(40); check.eq(ran[2], "kh2sora_menu_hp_max 100"); check.eq(#ran, 2)
end)

check.run("letters typed into the search box are not the page's keys", function()
	fresh(); open(); key("TAB"); S.entry:Type("he"); S.frame(); S.clear()
	for _, k in ipairs({ "E", "Q", "R", "R", "SPACE" }) do S.panel:OnKeyCodePressed(_G["KEY_" .. k]); S.frame() end
	check.eq(ui.st.query, "he"); check.eq(ui.st.cat, 1); check.eq(#ran, 0); check.eq(K.SetMenuOpen(), true)
end)

check.run("no Sora, or dead: the buttons that could not open anything are grey and say why", function()
	fresh(); me.sora = false; open(); go("abilities"); S.clear(); press(PAD.circle); check.eq(K.SetMenuOpen(), true); check.eq(#ran, 0); go("items"); press(PAD.circle); check.eq(#ran, 0)
	fresh(); me.alive = false; open(); go("abilities"); S.clear(); press(PAD.circle); check.eq(K.SetMenuOpen(), true); check.eq(#ran, 0); go("items"); press(PAD.circle); check.eq(ran[1], "kh2sora_items_menu", "the items open for a dead Sora too")
end)

check.run("behind GMod's menu nothing works it; another resolution", function()
	fresh(); open(); S.gameui = true; for _, b in pairs(PAD) do press(b) end; check.eq(K.SetMenuOpen(), true); check.eq(ui.st.cat, 1); check.eq(ui.st.cur, 1); S.gameui = nil; S.frame()
	S.w, S.h = 1280, 800; S.frame(); check.eq(S.panel.w, 1280); S.paint(); S.w, S.h = 1920, 1080; S.frame(); check.eq(S.panel.h, 1080)
end)

check.run("draws every page in both looks; in KH2's look no letter is missing", function()
	fresh(); open(); check.eq(S.seen("look=kh2"), true)
	for _, plain in ipairs({ 0, 1 }) do
		cvars.kh2sora_test_plainmenu = plain
		for c = 1, 8 do
			ui.st.cat, ui.st.cur, ui.st.first = c, 1, 1
			for _ = 1, 30 do press(PAD.down); words = {}; check.eq(S.paint() > 10, true); if plain == 0 then check.eq(#words, 0, "page " .. c .. ": " .. tostring(words[1])) end end
			if plain == 0 then S.shot("_" .. c) end
		end
		local at; local pv = K.CMenuPreview; K.CMenuPreview = function(w, h, x, y) at = { w, h, x, y }; return true end; go("look"); S.paint(); check.eq(at[3] > 900 and at[4] > 200, true, "the look's picture, under its row"); K.CMenuPreview = pv; S.paint(); press(PAD.circle); S.paint(); S.shot("_drop"); press(PAD.cross)
		-- the name tags' picture: its own function, also with KH2's screen switched off
		local nt, had = nil, cvars.kh2sora_feature_nametags
		cvars.kh2sora_feature_nametags, cvars.kh2sora_nametag_look, cvars.kh2sora_feature_hud, at = 1, "plate", 0, nil
		K.CMenuPreview = function() at = 1; return true end; K.NameTagPreview = function(w, h, x, y) nt = { w, h, x, y }; return true end
		go("nametag_look"); S.paint(); check.eq(nt[3] > 900 and nt[4] > 200 and nt[1] > 100 and nt[2] > 60, true, "the tags' picture"); check.eq(at, nil, "KH2's is off")
		K.NameTagsSpike = function() return true end; S.frame(); S.paint(); check.eq(K.SetMenuEnv.spike_tags, true); K.NameTagsSpike = nil; S.frame(); S.paint(); check.eq(K.SetMenuEnv.spike_tags, nil)
		cvars.kh2sora_feature_nametags, cvars.kh2sora_feature_hud, K.NameTagPreview, K.CMenuPreview = had, 1, nil, pv
	end
	check.eq(S.blendOn and true or false, false, "normal blending after it"); check.eq(big.kind, "EditablePanel")
end)

-- Data Axel plan Task 25: the page "Boss battles"
local g2 = {}
_G.player = _G.player or { GetAll = function() return { me } end }
local function bossPage(list) fresh(); for k in pairs(g2) do g2[k] = nil end; g2.kh2sora_boss_list = list; _G.GetGlobal2String = function(k, d) return g2[k] or d end; open(); press(PAD.r1); S.clear() end
local function drawn(id) S.paint(); for _, h in ipairs(ui.hot) do if h.row and h.row.id == id then return h end end end
local function at(s) for i, l in ipairs(S.logs) do if l:find(s, 1, true) then return i end end end
check.run("Boss battles by pad: one page to the right; the menu closes, then the spawn menu's command goes out; the press is not the game's", function()
	bossPage("roxas=Roxas;axel=Axel"); check.eq(require("kh2sora.core.setmenu").CATS[ui.st.cat].key, "bosses"); check.eq(drawn("boss_axel_data") ~= nil, true)
	press(PAD.down); S.clear(); S.pad.buttons = PAD.circle; S.frame(); check.eq(K.SetMenuOpen(), false); check.eq(table.concat(ran, "|"), "kh2sora_boss_spawn axel data")
	check.eq(at("SETTINGS close") < at("SETTINGS send kh2sora_boss_spawn axel data"), true); check.eq(S.sound(), "decide"); check.eq(K.Pad.Read().buttons, 0, "no swing"); S.pad.buttons = 0; S.frame()
end)
check.run("Heartless and Nobodies by pad: under the bosses on that page; the command goes out and the screen stays for the next one", function()
	bossPage("roxas=Roxas"); g2.kh2sora_enemy_list = "shadow=Shadow;dusk=Dusk"; S.frame(); check.eq(drawn("enemy_dusk") ~= nil, true); check.eq(drawn("enemy_clear") ~= nil, true)
	for _ = 1, 3 do press(PAD.down) end; S.clear(); press(PAD.circle); check.eq(K.SetMenuOpen(), true); press(PAD.circle); check.eq(K.SetMenuOpen(), true); check.eq(table.concat(ran, "|"), "kh2sora_enemy dusk|kh2sora_enemy dusk"); check.eq(K.Pad.Read().buttons, 0, "no swing")
end)
check.run("why the server sent no enemy stands in the screen that covers our message box: on that row, for a while", function()
	bossPage("roxas=Roxas"); g2.kh2sora_enemy_list = "shadow=Shadow;dusk=Dusk"; S.frame(); cvars.kh2sora_test_plainmenu = 1 -- (KH2's own letters are meshes, not words)
	local function reads(s) for i = #words, 1, -1 do words[i] = nil end; S.paint(); return table.concat(words, " "):find(s, 1, true) ~= nil end
	for _ = 1, 3 do press(PAD.down) end; press(PAD.circle); check.eq(reads("limit is reached"), false)
	check.eq(K.SetMenuNote("The host's limit is reached.", "enemy"), true); check.eq(reads("limit is reached"), true)
	S.frame(60); check.eq(reads("limit is reached"), true, "a second later"); press(PAD.down); check.eq(reads("limit is reached"), false, "another row"); press(PAD.up)
	K.SetMenuNote("The host's limit is reached.", "enemy"); S.frame(60 * 8); check.eq(reads("limit is reached"), false, "not for ever")
	check.eq(K.SetMenuNote("A duel?", "duel"), false, "only about what this screen calls")
	press(PAD.options); if K.SetMenuOpen() then S.frame(40) end; check.eq(K.SetMenuOpen(), false); check.eq(K.SetMenuNote("x", "enemy"), false, "closed"); cvars.kh2sora_test_plainmenu = 0
end)
check.run("the bosses' difficulty by pad: up from the first boss, confirm, one down, confirm; the page stays open and shows what the server has", function()
	local M = require("kh2sora.core.setmenu")
	for _, page in ipairs({ "bosses", "play" }) do
		if page == "bosses" then bossPage("roxas=Roxas;axel=Axel"); press(PAD.up) else fresh(); open(); go("boss_difficulty") end
		cvars.kh2sora_boss_difficulty = 1; S.frame(); S.paint()
		check.eq(M.CATS[ui.st.cat].key, page); local r = M.list(ui.st, ui.rows, K.SetMenuEnv)[ui.st.cur]; check.eq(r.id, "boss_difficulty"); check.eq(M.entry(r, M.value(ui.st, r, K.SetMenuEnv), K.SetMenuEnv), "Standard")
		S.clear(); press(PAD.circle); S.paint(); press(PAD.down); press(PAD.circle); S.frame(5)
		check.eq(table.concat(ran, "|"), "kh2sora_menu_boss_difficulty 2"); check.eq(K.SetMenuOpen(), true)
		cvars.kh2sora_boss_difficulty = 2; S.frame(); check.eq(M.entry(r, M.value(ui.st, r, K.SetMenuEnv), K.SetMenuEnv), "Proud"); cvars.kh2sora_boss_difficulty = 1
	end
	bossPage("roxas=Roxas"); me.admin = false; S.frame(); press(PAD.up); S.clear(); press(PAD.circle); check.eq(#ran, 0); check.eq(S.sound(), "error", "a guest cannot"); me.admin = true
end)
check.run("Boss battles by mouse, and by keys", function()
	bossPage("roxas=Roxas;axel=Axel"); S.paint(); local x, y = spot(function(h) return h.row and h.row.id == "boss_axel_data" end); click(x, y)
	check.eq(K.SetMenuOpen(), false); check.eq(ran[1], "kh2sora_boss_spawn axel data")
	bossPage("roxas=Roxas"); key("ENTER"); check.eq(ran[1], "kh2sora_boss_spawn roxas data")
	bossPage("roxas=Roxas;axel=Axel"); S.paint(); x, y = spot(function(h) return h.row and h.row.id == "boss_roxas_data" end); g2.kh2sora_boss_list = "axel=Axel"; click(x, y); check.eq(S.sound(), "error"); check.eq(#ran, 0, "he was gone as the mouse came down")
end)
check.run("Boss battles: confirm held since before the page calls nobody", function()
	bossPage("roxas=Roxas"); press(PAD.l1); S.pad.buttons = PAD.r1 + PAD.circle; S.frame(); check.eq(ui.st.cat, 2); S.frame(30); check.eq(#ran, 0); S.pad.buttons = 0; S.frame(); press(PAD.circle); check.eq(ran[1], "kh2sora_boss_spawn roxas data")
	bossPage("roxas=Roxas"); key("TAB"); S.entry:Type("data roxas"); S.frame()
	for i, r in ipairs(require("kh2sora.core.setmenu").list(ui.st, ui.rows, K.SetMenuEnv)) do if r.id == "boss_roxas_data" then ui.st.cur = i end end; S.frame(3); S.keys[KEY_ENTER] = true; S.entry:OnKeyCodeTyped(KEY_ENTER); S.panel:OnKeyCodePressed(KEY_ENTER); S.frame(3); check.eq(#ran, 0, "the Enter that leaves the search box"); S.keys[KEY_ENTER] = nil; S.frame()
	key("ENTER"); check.eq(ran[1], "kh2sora_boss_spawn roxas data")
end)
check.run("Boss battles: what this client knows about why not, and it follows while the page is open", function()
	local P, BS, M = require("kh2sora.core.bosspage"), require("kh2sora.core.bossspawn"), require("kh2sora.core.setmenu")
	local function why() S.frame(); S.paint(); for _, r in ipairs(M.list(ui.st, ui.rows, K.SetMenuEnv)) do if r.id == "boss_roxas_data" then return M.why(r, K.SetMenuEnv) end end error("no row of his") end
	bossPage("roxas=Roxas"); check.eq(why(), nil)
	g2.kh2sora_boss_on = "1"; check.eq(why(), BS.refuse_line("fight"))
	local function first() S.frame(); return M.list(ui.st, ui.rows, K.SetMenuEnv)[1].id end
	check.eq(first(), "boss_end"); K.TownGoesUp = function() return true end; check.eq(first(), "boss_leave", "on his way to the hidden arena he may leave as well"); me.alive = false; check.eq(first(), "boss_end"); me.alive = true; K.TownGoesUp = nil
	g2.kh2sora_boss_on = ""; check.eq(why(), nil, "over")
	g2.kh2sora_boss_who = "admins"; check.eq(why(), nil, "an admin"); me.admin = false; check.eq(why(), BS.refuse_line("admins")); g2.kh2sora_boss_who = "all"; check.eq(why(), nil)
	me.admin, g2.kh2sora_boss_who = false, "admins"; me.IsListenServerHost = function() return true end; check.eq(why(), nil, "the host of this game, as the server has it"); me.IsListenServerHost = nil; me.admin, g2.kh2sora_boss_who = true, "all"
	me.sora = false; check.eq(why(), P.NOBODY); me.sora = true; me.alive = false; check.eq(why(), P.DOWN); me.alive = true
	K.DownT0 = function() return 5 end; check.eq(why(), P.DOWN, "beaten by a boss, not dead for GMod yet"); K.DownT0 = nil
	K.DuelOpp = function() return {} end; check.eq(why(), BS.refuse_line("duel")); K.DuelOpp = nil; check.eq(why(), nil)
	cvars.kh2sora_feature_bosses = 0; check.eq(type(why()), "string"); press(PAD.circle); check.eq(#ran, 0); check.eq(S.sound(), "error"); cvars.kh2sora_feature_bosses = 1
	for _, h in ipairs(ui.hot) do check.eq(h.ev ~= "reset", true, "nothing to reset here") end
end)
check.run("Boss battles: 0, 1, 2 and 12 bosses in both looks and a small window; a server without the bosses' code", function()
	local many = {}; for i = 1, 12 do many[i] = "b" .. i .. "=Boss " .. i end
	for _, plain in ipairs({ 0, 1 }) do for _, w in ipairs({ { 1920, 1080 }, { 800, 600 } }) do for n, l in pairs({ none = "", one = "roxas=Roxas", two = "roxas=Roxas;axel=Axel", twelve = table.concat(many, ";") }) do
		bossPage(l); cvars.kh2sora_test_plainmenu = plain; S.w, S.h = w[1], w[2]; S.frame()
		for _ = 1, n == "twelve" and 12 or 1 do words = {}; check.eq(S.paint() > 10, true); if plain == 0 then check.eq(#words, 0, "a letter KH2 lacks: " .. tostring(words[1])) end; press(PAD.down) end
		if plain == 0 and w[1] == 1920 then
			S.shot("_boss_" .. n)
			if n == "two" then g2.kh2sora_boss_on = "1"; S.frame(); S.shot("_boss_fight") end
		end
		S.w, S.h = 1920, 1080
	end end end
	bossPage("roxas=Roxas;axel=Axel"); press(PAD.down); g2.kh2sora_boss_list = "roxas=Roxas"; S.frame(70); press(PAD.circle); check.eq(ran[1], "kh2sora_boss_spawn roxas data", "a second after Axel went: a press means Roxas")
	bossPage(nil); _G.GetGlobal2String = nil; S.frame(); S.paint(); press(PAD.circle); check.eq(#ran, 0); check.eq(K.SetMenuOpen(), true)
end)
check.run("the Sandlot's day: what this client knows about why not: the map, the days the server says it has, a fight; without the town's files no error", function()
	local M = require("kh2sora.core.setmenu")
	local g, map = {}, "gm_construct"
	_G.GetGlobal2String = function(k, d) return g[k] or d end; _G.game.GetMap = function() return map end
	local row; for _, r in ipairs(M.rows()) do if r.id == "town_day" then row = r end end
	local a, b, all = {}, {}, _G.player
	_G.player = { GetAll = function() return { a, b } end }
	local function why() S.frame(); return M.why(row, K.SetMenuEnv) end
	fresh(); open()
	check.eq(why(), "Only on the Twilight Town map.")
	K.Town, K.TownArea = require("kh2sora.core.town"), function() return nil end
	check.eq(why(), "Only on the Twilight Town map."); map = "gm_twilight_town"; check.eq(why(), "Not in the server's build. Run Setup again.")
	g.kh2sora_town_days = "0 1"; check.eq(why(), nil); g.kh2sora_boss_on = "1"; check.eq(why(), "Not during a fight."); g.kh2sora_boss_on = ""
	K.DuelOpp = function(p) return p == b and a or nil end; check.eq(why(), "Not during a fight.", "others duel"); K.DuelOpp = nil; check.eq(why(), nil)
	K.InBossFight = function(p) return p == a end; check.eq(why(), "Not during a fight.", "another one's end scene"); K.InBossFight = nil
	map = "gm_flatgrass"; K.TownArea = function() return {} end; check.eq(why(), nil, "the test command's town"); K.Town, K.TownArea = nil, nil; _G.player = all
end)
check.run("the skateboard: on from his page, off again; why not under the row; the deck's picture; without a build grey, no error", function()
	local M, Board = require("kh2sora.core.setmenu"), require("kh2sora.core.board")
	local riding, refuse, built, pics = nil, nil, { sora = true, tr = true }, 0
	K.BoardMode, K.BoardRefuse, K.BoardsBuilt = function() return riding end, function() return refuse end, function() return built end
	K.BoardPreview = function(w, h) pics = pics + 1; check.eq(w > 0 and h > 0, true); return true end
	fresh(); cvars.kh2sora_board_deck = "auto"; open(); go("board"); S.paint(); S.clear(); press(PAD.circle)
	check.eq(ran[1], "kh2sora_menu_board 1"); check.eq(K.SetMenuOpen(), false, "the menu goes, he rides")
	riding = "board_idle"; fresh(); open(); go("board"); S.clear(); press(PAD.circle); check.eq(ran[1], "kh2sora_menu_board 0"); riding = nil
	refuse = "form"; fresh(); open(); go("board"); S.clear(); words = {}; S.paint(); press(PAD.circle); check.eq(#ran, 0); check.eq(M.why(ui.rows[1], K.SetMenuEnv), nil); check.eq(K.SetMenuEnv.board_no, Board.WHY.form); refuse = nil
	fresh(); cvars.kh2sora_board_deck = "auto"; open(); go("board_deck"); S.paint(); check.eq(pics > 0, true, "its picture"); press(PAD.circle); S.paint(); press(PAD.down); S.clear(); press(PAD.circle); check.eq(ran[1], "kh2sora_board_deck sora")
	built = nil; fresh(); open(); go("board"); S.clear(); press(PAD.circle); check.eq(#ran, 0); S.paint()
	cvars.kh2sora_feature_board = 0; fresh(); cvars.kh2sora_feature_board = 0; K.BoardsBuilt = function() error("nothing is read while the host has it off") end; open(); go("board"); S.paint()
	K.BoardMode, K.BoardRefuse, K.BoardsBuilt, K.BoardPreview = nil, nil, nil, nil; fresh(); open(); go("board"); S.paint()
end)
check.run("an open list: a long name with a reason why it is grey is cut, so that the reason stays inside the list; so does a long name with a hint", function()
	fresh(); cvars.kh2sora_test_plainmenu = 1; open(); go("keyblade"); press(PAD.circle)
	local real, at, px = draw.SimpleText, {}, 20
	local sf, gs = surface.SetFont, surface.GetTextSize
	surface.SetFont = function(f) px = tonumber(f:match("%d+$")) or px end; surface.GetTextSize = function(t) return #t * px * 0.5, px end
	draw.SimpleText = function(t, f, x) at[#at + 1] = { t, x, x + #t * tonumber(f:match("%d+$")) * 0.5 } end
	local long, why = ("My favourite song from a very long album "):rep(2), "rename it with plain letters and numbers"
	for _, o in ipairs({ { "a", long, grey = why }, { "a", long, hint = why }, { "a", long }, { "a", "Short", grey = why } }) do
		ui.st.drop.options, ui.st.drop.cur, ui.st.drop.first = { o, { "b", "Other" } }, 1, 1; at = {}; S.paint()
		local name, reason
		for _, t in ipairs(at) do if t[1]:sub(1, 2) == o[2]:sub(1, 2) then name = t elseif t[1] == why then reason = t end end
		check.eq(name ~= nil, true); check.eq(name[3] < 1745, true, "the name"); check.eq(reason ~= nil, o.grey ~= nil or o.hint ~= nil)
		if reason then check.eq(reason[3] <= 1745, true, "the reason ends at " .. reason[3]); check.eq(name[3] <= reason[2], true, "not over each other") end
	end
	draw.SimpleText, surface.SetFont, surface.GetTextSize, cvars.kh2sora_test_plainmenu = real, sf, gs, 0
end)
check.run("the gestures: chosen on his page, the menu goes; why not under the row; nothing is read while the host has them off", function()
	local GM, LIST = require("kh2sora.core.gesturemenu"), require("kh2sora.core.gesture").LIST
	local why, list = nil, LIST
	K.GestureList, K.GestureWhy, K.GestureLast = function() return list end, function() return why end, function() return "hi" end
	fresh(); open(); go("gesture"); S.paint(); S.clear(); press(PAD.circle); S.paint(); press(PAD.down); press(PAD.circle)
	check.eq(ran[1], "kh2sora_gesture cheer"); check.eq(K.SetMenuOpen(), false)
	why = "form"; fresh(); open(); go("gesture"); S.clear(); S.paint(); press(PAD.circle); check.eq(#ran, 0); check.eq(K.SetMenuEnv.gesture_no, GM.WHY.form); check.eq(K.SetMenuOpen(), true); why = nil
	list = nil; fresh(); open(); go("gesture"); S.clear(); S.paint(); press(PAD.circle); check.eq(#ran, 0)
	fresh(); cvars.kh2sora_feature_gestures = 0; K.GestureList = function() error("nothing is read while the host has it off") end; open(); S.paint()
	K.GestureList, K.GestureWhy, K.GestureLast = nil, nil, nil; fresh(); open(); go("gesture"); S.paint()
end)
