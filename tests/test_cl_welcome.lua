-- cl_welcome.lua (the three cards for new players) with cl_abilmenu.lua, which reads the pad, and the settings screen, under small GMod stubs.
-- KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local build
local check = require("lib.check")
local S = require("lib.abil_stub")(os.getenv("KH2SORA_HUD_GEN") or "tests/fixtures/hud_fake.lua")
local K, cvars, cmds, me, ran = KH2Sora, S.cvars, S.cmds, S.me, S.ran
local PAD = { up = 0x1000, down = 0x2000, left = 0x4000, right = 0x8000, l1 = 0x10, r1 = 0x20, cross = 1, circle = 2, square = 4, tri = 8, options = 0x100, create = 0x200 }
local HostSet = require("kh2sora.core.hostset")
local START = { kh2sora_layout = "jp", kh2sora_layout_gmod = "west", kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure", kh2sora_test_plainmenu = 0, kh2sora_live_enable = 0, kh2sora_debug_tools = 0,
	kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_feature_guard = 1, kh2sora_feature_townareas = 1, kh2sora_magic_level = 1 }
for _, r in ipairs(HostSet.ROWS) do START[r.switch] = 1 end
local cv0 = GetConVar
_G.GetConVar = function(n) local c = cv0(n); c.GetDefault = function() return tostring(START[n] or 0) end; return c end
_G.CreateClientConVar = _G.GetConVar
local alone, map, spawnmenu = true, "gm_construct", false
_G.game = { SinglePlayer = function() return alone end, GetMap = function() return map end }
_G.player = { GetAll = function() return { me } end }
_G.player_manager = { AllValidModels = function() return {} end }
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.TEXT_ALIGN_CENTER = 1
for i, k in ipairs({ "KEY_LEFT", "KEY_RIGHT", "KEY_A", "KEY_D", "KEY_F", "KEY_TAB" }) do _G[k] = 50 + i end
_G.cvars = { AddChangeCallback = function() end }
_G.g_SpawnMenu = { IsVisible = function() return spawnmenu end }
local words = {}
_G.draw = { NoTexture = function() end, SimpleText = function(t) words[#words + 1] = t end, RoundedBox = function() end }
local px = 20
surface.SetFont = function(f) px = tonumber(f:match("%d+$")) or px end
surface.GetTextSize = function(t) return #t * px * 0.5, px end
_G.vgui.Create = function(kind)
	local p = { kind = kind }
	for _, f in ipairs({ "SetPos", "MakePopup", "SetPaintBackground", "SetUpdateOnType", "SetText", "RequestFocus" }) do p[f] = function() end end
	function p:HasFocus() return false end
	function p:SetSize(w, h) self.w, self.h = w, h end
	function p:Remove() self.removed = true end
	if kind == "EditablePanel" then S.panel = p end
	return p
end
input.LookupBinding = function(b) return ({ ["+attack"] = "MOUSE1", ["+attack2"] = "MOUSE2", ["+jump"] = "SPACE", ["+speed"] = "SHIFT", ["+menu"] = "q", invnext = "MWHEELDOWN" })[b] end
_G.file.Delete = function(p) S.files[p] = nil end
_G.GetGlobal2String = function(_, d) return d end
K.HasFile, K.RollLevel, K.SpellName, K.CharacterOf = function() return true end, function() return 3 end, function() return "Fire" end, function() return "sora" end
K.ItemsOn = function() return true end
K.EngineMoves = function() return me.engine == true end
K.MagicOn = function() return cvars.kh2sora_feature_magic == 1 end
local vel = 0
function me:GetVelocity() return { Length2D = function() return vel end } end
function me:IsOnGround() return self.ground ~= false end
function me:InVehicle() return self.car == true end
function me:Health() return self.hp or 100 end
function me:GetKS_bmode() return 0 end
function me:IsAdmin() return true end
function me:IsSuperAdmin() return true end
function me:GetNW2Float() return 0 end

local WAS, MARK = "kh2sora/was_sora.txt", "kh2sora/welcome.txt"
dofile("addon/kh2sora/lua/kh2sora/cl_setmenu.lua")
local function frame(n) for _ = 1, n or 1 do S.hooks["Think/kh2sora_welcome"](); S.frame() end end
local function press(b) S.pad.buttons = b; frame(); S.pad.buttons = 0; frame() end
local function hold(b, n) S.pad.buttons = b; frame(n or 40); S.pad.buttons = 0; frame() end
local down = {} -- keys and the mouse's buttons, by number
input.IsButtonDown = function(b) return down[b] == true end
local function key(k) S.panel:OnKeyCodePressed(_G["KEY_" .. k]); frame() end
local function start(files) -- a new game of a player with these files; he stands there, no Sora yet
	if K.WelcomeOpen and K.WelcomeOpen() then cmds.kh2sora_welcome(me, nil, {}) end
	if K.SetMenuOpen() then cmds.kh2sora_settings(me, nil, {}) end
	for k in pairs(S.files) do S.files[k] = nil end
	for k, v in pairs(files or {}) do S.files[k] = v end
	for k, v in pairs(START) do cvars[k] = v end
	alone, map, spawnmenu, vel, S.gameui, S.cursor, K.InputDevice = true, "gm_construct", false, 0, nil, nil, "pad"
	me.alive, me.mode, me.sora, me.ground, me.car, me.hp, me.engine = true, "idle", false, true, false, 100, false
	S.pad.buttons, S.pad.lx, S.pad.ly = 0, 0, 0
	dofile("addon/kh2sora/lua/kh2sora/cl_welcome.lua")
	frame(5); S.clear(); for i = #S.chat, 1, -1 do S.chat[i] = nil end
end
local function become() me.sora = true; S.files[WAS] = S.files[WAS] or "1"; frame(150) end -- (cl_comfort.lua writes that file within half a second)
local function is(open, msg) check.eq(K.WelcomeOpen(), open, msg) end
local function card() return K.WelcomePage.st.card end

check.run("a new player becomes Sora: two calm seconds, then the cards; read to the end = never again", function()
	start(); frame(300); is(false, "no Sora yet"); me.sora = true; S.files[WAS] = "1"; frame(60); is(false, "not at once"); check.eq(S.files[MARK], "wait"); frame(90); is(true)
	check.eq(S.seen("WELCOME open src=first"), true); check.eq(S.sound(), "submenu"); check.eq(K.AbilMenuOpen(), true, "the HUD, the names, the game see a page over the screen"); check.eq(K.Pad.Read().buttons, 0)
	check.eq(card(), 1); press(PAD.circle); check.eq(card(), 2); press(PAD.circle); check.eq(card(), 3); S.pad.buttons = PAD.circle; frame(); is(false); check.eq(K.Pad.Read().buttons, 0, "the press that ends it is no swing")
	S.pad.buttons = 0; frame(300); is(false); check.eq(S.files[MARK], "1"); check.eq(K.PadGate.on, false); check.eq(S.panel.removed, true, "the mouse is the game's again")
	local f = { [WAS] = "1", [MARK] = "1" }; start(f); become(); is(false, "the next game")
end)

check.run("not for who knows the mod, nor in a live test's copy", function()
	start({ [WAS] = "1" }); become(); is(false); check.eq(S.files[MARK], nil); start({ [WAS] = "0" }); become(); is(false, "he switched it off once: he knows it too")
	start(); cvars.kh2sora_live_enable = 1; become(); is(false); check.eq(S.files[MARK], nil)
	start({ [WAS] = "1", [MARK] = "wait" }); become(); is(true, "the map changed before he had it")
end)

check.run("the skip button is held for half a second, on every card; a short press only shows the hint", function()
	for i = 1, 3 do
		start(); become(); for _ = 2, i do press(PAD.circle) end; S.clear(); press(PAD.cross); is(true, "short"); check.eq(card(), i); check.eq(#ran, 0); check.eq(S.files[MARK], "wait"); check.eq(require("kh2sora.core.welcome").hinted(K.WelcomePage.st), true)
		S.pad.buttons = PAD.cross; frame(20); is(true, "a third of a second"); S.paint(); check.eq(K.WelcomePage.st.skip > 0.4, true, "the bar"); S.pad.buttons = 0; frame(); is(true); check.eq(K.WelcomePage.st.skip, 0); frame(300)
		S.pad.buttons = PAD.cross; frame(40); is(false, "held"); check.eq(K.Pad.Read().buttons, 0, "still down: no jump"); S.pad.buttons = 0; frame()
	end
	start(); become(); S.pad.buttons = PAD.cross; frame(10); cvars.kh2sora_layout = "west"; frame(60); is(true, "another button is it now: that one was not pressed"); S.pad.buttons = 0; frame()
	start(); S.pad.buttons = PAD.cross; me.sora = true; frame(); cmds.kh2sora_welcome(me, nil, {}); frame(60); is(true, "held since before the cards")
	start(); K.InputDevice = "keyboard"; become(); hold(PAD.cross, 90); is(true, "the page shows keys: his first press on the pad, however long")
end)

check.run("one button skips all; it says where it is", function()
	start(); become(); hold(PAD.cross); is(false); check.eq(S.files[MARK], "1"); check.eq(#S.chat, 1); check.eq(S.chat[1]:find("Show the welcome", 1, true) ~= nil, true); frame(300); is(false)
	start(); become(); check.eq(S.hooks["OnPauseMenuShow/kh2sora_welcome"](), false, "Esc"); frame(); is(false, "a normal press"); check.eq(S.hooks["OnPauseMenuShow/kh2sora_welcome"](), nil)
end)

check.run("never in a menu, a fight, a duel, a vehicle, dead, moving, while the town changes", function()
	local g2 = {}; _G.GetGlobal2String = function(k, d) return g2[k] or d end
	local cases = {
		menu = { function() spawnmenu = true end, function() spawnmenu = false end }, chat = { function() S.cursor = true end, function() S.cursor = nil end }, esc = { function() S.gameui = true end, function() S.gameui = nil end },
		enemy = { function() K.StanceMode = function() return 1 end end, function() K.StanceMode = nil end }, duel = { function() K.DuelOpp = function() return {} end end, function() K.DuelOpp = nil end },
		invite = { function() K.ReactionSlot = { top = function() return { id = "duel_invite" } end } end, function() K.ReactionSlot = nil end },
		boss = { function() K.InBossFight = function() return true end end, function() K.InBossFight = nil end }, others = { function() g2.kh2sora_boss_on = "1" end, function() g2.kh2sora_boss_on = "" end },
		white = { function() K.BossWhite = 1 end, function() K.BossWhite = 0 end }, car = { function() me.car = true end, function() me.car = false end }, dead = { function() me.alive = false end, function() me.alive = true end },
		run = { function() vel = 200 end, function() vel = 0 end }, air = { function() me.ground = false end, function() me.ground = true end }, veil = { function() K.TownVeil = function() return 0.5 end end, function() K.TownVeil = nil end },
		arena = { function() K.TownGoesUp = function() return true end end, function() K.TownGoesUp = nil end },
		noclip = { function() me.engine = true end, function() me.engine = false end }, board = { function() K.BoardMode = function() return "roll" end end, function() K.BoardMode = nil end }, held = { function() S.pad.buttons = PAD.square end, function() S.pad.buttons = 0 end },
		score = { function() down[67] = true end, function() down[67] = nil end }, physgun = { function() down[107] = true end, function() down[107] = nil end },
	}
	for n, c in pairs(cases) do
		start(); c[1](); become(); frame(200); is(false, n); c[2](); frame(60); is(false, n .. ": a little later"); frame(120); is(true, n .. " over")
	end
end)

check.run("danger closes it, he can fight at once; it comes back on the same card when it is quiet; the third time it stays away", function()
	start(); become(); press(PAD.circle); check.eq(card(), 2)
	K.StanceMode = function() return 1 end; frame(); is(false); check.eq(K.PadGate.on, false); check.eq(S.files[MARK], "wait"); check.eq(S.seen("WELCOME close why=enemy"), true); check.eq(#S.chat, 1); frame(300); is(false)
	K.StanceMode = nil; frame(150); is(true); check.eq(card(), 2)
	me.hp = 90; frame(); is(false, "hit"); frame(150); is(false, "a hit keeps it away longer"); frame(200); is(true); me.mode = "flinch"; frame(); is(false); me.mode = "idle"; frame(400); is(false, "three times"); check.eq(S.files[MARK], "1")
	check.eq(S.chat[#S.chat]:find("Show the welcome", 1, true) ~= nil, true)
	start(); become(); me.hp = 100; me.hp = 120; frame(); is(true, "healed is no hit"); me.sora = false; frame(); is(false, "no Sora any more")
end)

check.run("the scheme: at once, the button that goes on changes with it; without our module it is the other setting", function()
	start(); become(); S.clear(); press(PAD.right); check.eq(ran[1], "kh2sora_layout west"); cvars.kh2sora_layout = "west"; frame(); S.paint()
	press(PAD.cross); check.eq(card(), 2, "Cross goes on now"); press(PAD.left); check.eq(card(), 1); press(PAD.circle); is(true); hold(PAD.circle); is(false, "Circle skips")
	local had = K.LAYOUT_CVAR; K.LAYOUT_CVAR = "kh2sora_layout_gmod"; start(); become(); S.clear(); press(PAD.left); check.eq(ran[1], "kh2sora_layout_gmod jp"); check.eq(#ran, 1); K.LAYOUT_CVAR = had
end)

check.run("the page follows the device; the pad's first press only tells that it is there; keys and mouse", function()
	start(); K.InputDevice = "keyboard"; become(); S.paint(); check.eq(K.WelcomePage.cards[1].pick, nil); press(PAD.cross); is(true, "no skip"); check.eq(card(), 1); S.paint(); check.eq(K.WelcomePage.cards[1].pick ~= nil, true); check.eq(K.InputDevice, "pad")
	key("ENTER"); check.eq(card(), 2); check.eq(K.InputDevice, "keyboard"); S.paint(); key("Q"); check.eq(card(), 1); key("E"); check.eq(card(), 2); key("SPACE"); check.eq(card(), 3); key("BACKSPACE"); is(false)
	start(); become(); S.paint()
	local function spot(ev, v) for _, h in ipairs(K.WelcomePage.hot) do if h.ev == ev and (v == nil or h.arg == v) then return (h.x0 + h.x1) / 2, (h.y0 + h.y1) / 2 end end error("no " .. ev) end
	local function click(ev, v) S.paint(); S.mouse(spot(ev, v)); S.panel:OnMousePressed(MOUSE_LEFT); frame() end
	S.clear(); click("pick", "west"); check.eq(ran[1], "kh2sora_layout west"); click("confirm"); check.eq(card(), 2); click("go", 1); check.eq(card(), 1); click("skip"); is(false, "a click")
end)

check.run("no other page over it, nothing opens under it; OPTIONS does nothing", function()
	start(); become(); S.pad.buttons = PAD.options; frame(50); S.pad.buttons = 0; frame(); is(true); check.eq(K.SetMenuOpen(), false); check.eq(S.seen("ABIL screen open"), false); K.SetMenuPad(); check.eq(K.SetMenuOpen(), false)
	S.gameui = true; press(PAD.circle); check.eq(card() == 1 or not K.WelcomeOpen(), true, "behind Garry's Mod's menu nothing works it"); S.gameui = nil
end)

check.run("opened again: the settings' button, the command; there an enemy near does not close it, a hit does and it stays closed", function()
	start({ [WAS] = "1" }); become(); cmds.kh2sora_welcome(me, nil, {}); is(true); K.StanceMode = function() return 1 end; frame(5); is(true); K.StanceMode = nil; me.hp = 50; frame(); is(false); frame(300); is(false); check.eq(S.files[MARK], nil); check.eq(#S.chat, 0)
	cmds.kh2sora_welcome(me, nil, {}); is(true); cmds.kh2sora_welcome(me, nil, {}); is(false, "the command again closes it")
	S.cursor = true; cmds.kh2sora_welcome(me, nil, {}); is(false, "not over the chat"); cmds.kh2sora_welcome(me, nil, { "menu" }); is(true, "from a menu"); S.cursor = nil; hold(PAD.cross)
	me.sora = false; cmds.kh2sora_welcome(me, nil, {}); is(false); check.eq(S.seen("WELCOME refused why=notsora"), true)
	me.sora = true; cmds.kh2sora_settings(me, nil, {}); frame(); local ui, M = K.SetPage, require("kh2sora.core.setmenu")
	for i, r in ipairs(M.list(ui.st, ui.rows, K.SetMenuEnv)) do if r.id == "welcome" then ui.st.cur = i end end
	S.clear(); S.pad.buttons = PAD.circle; frame(); check.eq(K.SetMenuOpen(), false); check.eq(ran[1], "kh2sora_welcome menu"); cmds.kh2sora_welcome(me, nil, { "menu" }); frame(5); is(true); check.eq(card(), 1, "the press that opened it does not go on"); S.pad.buttons = 0; frame(); hold(PAD.cross); is(false)
	start(); become(); hold(PAD.cross); S.clear(); cmds.kh2sora_welcome(me, nil, {}); hold(PAD.cross); check.eq(#S.chat, 1, "skipped by hand: he knows where it is")
end)

check.run("without a build (a stand-in figure) the cards wait for Setup, though he has been Sora by then", function()
	K.StandIn = function() return true end; start(); become(); frame(300); is(false); check.eq(S.files[MARK], "nobuild"); check.eq(S.files[WAS], "1")
	cmds.kh2sora_welcome(me, nil, {}); is(true, "by hand he may"); press(PAD.circle); cmds.kh2sora_welcome(me, nil, {}); check.eq(S.files[MARK], "nobuild", "that does not use it up")
	K.StandIn = function() return false end; start({ [WAS] = "1", [MARK] = "nobuild" }); become(); is(true, "Setup has run"); check.eq(S.files[MARK], "wait"); hold(PAD.cross); check.eq(S.files[MARK], "1")
	start({ [WAS] = "1" }); K.StandIn = function() return true end; become(); check.eq(S.files[MARK], nil, "who knows the mod stays one who does"); K.StandIn = nil
	start(); K.HasFile = function(p) return p ~= require("kh2sora.core.nobuild").MODEL end; become(); is(false, "alone: the server has no Sora either, so he is no stand-in (seen live)"); check.eq(S.files[MARK], "nobuild"); K.HasFile = function() return true end
	start(); local late = false; K.StandIn = function() return late end; me.sora = true; frame(10); late = true; frame(200); check.eq(S.files[MARK], "nobuild", "his figure comes a moment after"); is(false); K.StandIn = nil
end)

check.run("another addon breaks something every frame: the second Esc closes it all the same", function()
	start(); become(); local h = me.Health; me.Health = function() error("another addon") end
	check.eq(pcall(frame), false); check.eq(S.hooks["OnPauseMenuShow/kh2sora_welcome"](), false); pcall(frame); is(true); check.eq(S.hooks["OnPauseMenuShow/kh2sora_welcome"](), false); is(false); check.eq(K.PadGate.on, false); check.eq(S.panel.removed, true)
	me.Health = h; frame(300); is(false); check.eq(S.files[MARK], "1")
end)

check.run("a caps lock that is on is no held key", function() start(); down[104], down[105], down[106] = true, true, true; become(); is(true); down[104], down[105], down[106] = nil, nil, nil end)

check.run("a new player opens it by hand and is hit: not again by itself", function()
	start(); me.sora = true; frame(5); cmds.kh2sora_welcome(me, nil, {}); is(true); me.hp = 50; frame(); is(false); check.eq(S.files[MARK], "1"); frame(500); is(false)
end)

check.run("the live tests' way: only with the debug tools; a new player once more", function()
	start({ [WAS] = "1", [MARK] = "1" }); cvars.kh2sora_live_enable = 1; cmds.kh2sora_dbg_welcome(me, nil, { "first" }); become(); is(false); cvars.kh2sora_debug_tools = 1; cmds.kh2sora_dbg_welcome(me, nil, { "first" }); frame(150); is(true)
	cmds.kh2sora_dbg_welcome(me, nil, { "card", "3" }); check.eq(card(), 3)
end)

check.run("what it knows of the server and the build: off or missing is not on the cards", function()
	local function text() frame(); S.paint(); local t = {}; for _, c in ipairs(K.WelcomePage.cards) do for _, x in ipairs(c.cells or {}) do t[#t + 1] = x.title .. " " .. x.sub end; for _, x in ipairs(c.tiles or {}) do t[#t + 1] = x.title .. " " .. x.text end end return table.concat(t, "\n") end
	local function has(s) return text():find(s, 1, true) ~= nil end
	_G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and "roxas=Roxas;axel=Axel" or d end
	K.DriveRows = function() return { { id = "valor", grey = true, why = "bars" } } end; K.DriveMenuToggle = K.DriveMenuToggle or function() end
	start(); become(); check.eq(has("Drive Form"), true); check.eq(has("Data Roxas or Data Axel"), true); check.eq(has("Twilight Town"), true); check.eq(has("Lock on"), true)
	K.DriveRows = function() return { { id = "valor", grey = true, why = "nobuild" } } end; frame(40); check.eq(has("Drive Form"), false, "no form in this build")
	for sw, w in pairs({ kh2sora_feature_bosses = "boss", kh2sora_feature_town = "Twilight Town", kh2sora_feature_lockon = "Lock on", kh2sora_feature_guard = "Guard", kh2sora_feature_magic = "Magic at once", kh2sora_feature_music = "music" }) do
		check.eq(has(w), true, w); cvars[sw] = 0; frame(40); check.eq(has(w), false, sw); cvars[sw] = 1; frame(40)
	end
	K.HasFile = function(p) return not p:find("axel", 1, true) and not p:find("town_tt07", 1, true) end; frame(40); check.eq(has("Data Axel"), false); check.eq(has("Data Roxas"), true); check.eq(has("tram"), false)
	alone = false; cvars.sbox_maxnpcs = 0; K.HasFile = function(p) return not p:find("town", 1, true) end; frame(40); check.eq(has("Zombie"), false); cvars.sbox_maxnpcs = 10; frame(40); check.eq(has("Zombie"), true); alone = true; frame(40); check.eq(has("Twilight Town"), false); K.HasFile = function() return true end
	local g0 = _G.GetGlobal2String
	local list, who = "", "all"; _G.GetGlobal2String = function(k, d) return k == "kh2sora_enemy_list" and list or k == "kh2sora_enemy_who" and who or g0(k, d) end
	local function note() frame(40); S.paint(); return K.WelcomePage.cards[3].note end
	check.eq(note(), nil); list = "shadow=Shadow"; check.eq(note() ~= nil, true); alone, who = false, "admins"; check.eq(note() ~= nil, true, "an admin"); me.IsAdmin = function() return false end; check.eq(note(), nil, "he may not call them")
	me.IsAdmin = function() return true end; alone, _G.GetGlobal2String = true, g0
	map = "gm_twilight_town"; frame(40); check.eq(has("You are in it!"), true)
	alone, me.IsAdmin = false, function() return false end; _G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and "roxas=Roxas" or k == "kh2sora_boss_who" and "admins" or d end; frame(40); check.eq(has("An admin can call Data Roxas"), true)
	me.IsAdmin = function() return true end; K.CharacterOf = function() return "roxas" end; frame(40); S.paint(); check.eq(K.WelcomePage.cards[1].title, "You are Roxas now!"); K.CharacterOf = function() return "sora" end
end)

check.run("draws all cards for every device, in both looks, on small and wide screens, with PC and disc pictures", function()
	_G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and "roxas=Roxas;axel=Axel" or d end; K.DriveRows = function() return { { id = "valor" } } end
	for _, plain in ipairs({ 0, 1 }) do for _, w in ipairs({ { 1920, 1080 }, { 800, 600 }, { 3440, 1440 }, { 1280, 800 } }) do for _, dev in ipairs({ "pad", "keyboard" }) do for _, name in ipairs({ "DualSense", "Xbox 360 Controller" }) do
		start(); become(); K.InputDevice, cvars.kh2sora_test_padname, cvars.kh2sora_test_plainmenu = dev, name, plain; S.w, S.h = w[1], w[2]
		for i = 1, 3 do
			K.WelcomePage.st.card = i; frame(); words = {}; check.eq(S.panel.w, w[1]); check.eq(S.paint() > 10, true)
			if plain == 0 and os.getenv("KH2SORA_HUD_GEN") then for _, l in ipairs(words) do check.eq(l, "_", "KH2's letters lack one") end end
			for _, h in ipairs(K.WelcomePage.hot) do check.eq(h.x0 >= 0 and h.y0 >= 0 and h.x1 <= w[1] and h.y1 <= w[2], true, "on the screen") end
		end
	end end end end
	S.w, S.h, cvars.kh2sora_test_padname = 1920, 1080, ""; check.eq(S.blendOn and true or false, false, "normal blending after it")
end)
