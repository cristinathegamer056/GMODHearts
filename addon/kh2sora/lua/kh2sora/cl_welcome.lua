-- The small welcome for new players, client: three cards in the settings screen's look (decided, 2026-12-26). What stands on them and when they may come:
-- core/welcome.lua. Here: this player's game as that file wants it, opening and closing, pad / keys / mouse, drawing.
--   comes by itself once, when somebody is Sora or Roxas on this PC for the first time and all is calm: no data/kh2sora/was_sora.txt as this file loads (cl_comfort.lua
--     writes that one later). Its own mark, data/kh2sora/welcome.txt: "wait" = he became Sora and has not seen it through, "nobuild" = he is Sora, but this PC draws
--     only a stand-in figure (KH2Sora.StandIn): it waits until Setup has run, "1" = done. Never in a -Live test copy
--   again: the settings' button (page Sora), the command kh2sora_welcome
--   In multiplayer he stands there unprotected and nobody waits for him: only his own command is idle (KH2Sora.AbilMenuOpen() is true). So a hit, an enemy near, a duel's
--     invitation, a boss's start and the like close it by themselves, and it comes back when it is quiet, on the same card
--   pad: the layout's confirm = on, cancel HELD = skip all, left / right = the control scheme on the first card, else back / on, L1 / R1 = back / on. The first press of a pad
--     while the page shows the keyboard only says that the pad is there. Keys: Enter / Space, Esc / Backspace (a normal press), arrows or A / D, Q / E; the mouse does all of it
--   KH2Sora.WelcomeOpen() -> bool      KH2Sora.WelcomeThink(held, new, x, y, dev)   every frame while it is open (cl_abilmenu.lua, which reads the pad)
-- Logs "kh2sora: WELCOME open src=first|again|cmd|menu", "WELCOME close why=..", "WELCOME refused why=.."
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local W = include("kh2sora/core/welcome.lua")
local Gate = include("kh2sora/core/padgate.lua")
local Btn = include("kh2sora/core/buttons.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Page = include("kh2sora/core/abilpage.lua")
local HudClip = include("kh2sora/core/hudclip.lua")
local Magic = include("kh2sora/core/magic.lua")
local Character = include("kh2sora/core/character.lua")
local BossPage = include("kh2sora/core/bosspage.lua")
local Town = include("kh2sora/core/town.lua")
local MobPage = include("kh2sora/core/mobpage.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
local NoBuild = include("kh2sora/core/nobuild.lua")
assert(MobPage and NoBuild and W and Gate and Btn and Glyph and Page and HudClip and Magic and Character and BossPage and Town and Pack, "kh2sora: a core file of cl_welcome.lua did not load")

local WAS, MARK = "kh2sora/was_sora.txt", "kh2sora/welcome.txt"
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true } -- core/loco.lua HURT (as cl_cmenu.lua)
local STEP = 0.2 -- s between two looks whether it may come
local SLOW = 10 -- u/s: slower stands still
local SETTLED = 0.5 -- s after he became Sora his figure is there, and one can tell whether it is a stand-in (ours)
local HIT = 3 -- s a hit keeps it away
local AGAIN = 0.5 -- s: the cards follow the server's switches
local LAST_KEY, LOCKS = 111, { [104] = true, [105] = true, [106] = true } -- the keyboard and the mouse (Enums/BUTTON_CODE); a lock that is on counts as down there
local STICK_ON = 0.5 -- as cl_abilmenu.lua
local B_L1, B_R1, B_LEFT, B_RIGHT = 0x0010, 0x0020, 0x4000, 0x8000 -- cl_pad.lua Pad.BTN
local band, bor = bit.band, bit.bor

local marked = file.Read(MARK, "DATA")
local due = W.due(marked, file.Exists(WAS, "DATA"))
local forced = false -- a live test plays a new player
local ui = { st = W.new(), hot = {} }
KH2Sora.WelcomePage = ui -- for the tests
local panel, hand, panelW, panelH
local ev, repX = {}, {}
local calm, cuts, hitAt, lastHp = {}, {}, nil, nil

local cvs = {}
local function num(name)
	local c = cvs[name]
	if not c then
		c = GetConVar(name)
		cvs[name] = c
	end
	return c and tonumber(c:GetString()) or 0
end
local function str(name)
	local c = GetConVar(name)
	return c and c:GetString() or ""
end
local function play(name)
	if name and KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end
local function g2(name) return GetGlobal2String and GetGlobal2String(name, "") or "" end
local function mark(s)
	marked = s
	file.CreateDir("kh2sora")
	file.Write(MARK, s)
end

function KH2Sora.WelcomeOpen() return panel ~= nil end

-- ---------------------------------------------------------------- his game, now
local s = {}
local function look(me)
	local now, K, mode = RealTime(), KH2Sora, me.GetMode and Pack.mode_name(me:GetMode()) or "idle"
	local hp = me:Health()
	if lastHp and hp < lastHp or HURT[mode] then hitAt = now end
	lastHp = hp
	local top = K.ReactionSlot and K.ReactionSlot.top()
	s.sora, s.alive = K.IsSora(me), me:Alive()
	s.vehicle = me:InVehicle()
	s.boss = K.InBossFight ~= nil and K.InBossFight(me) or K.BossIntroHolds ~= nil and K.BossIntroHolds() or (K.BossWhite or 0) > 0 or K.TownGoesUp ~= nil and K.TownGoesUp()
	s.server_boss = g2("kh2sora_boss_on") == "1"
	s.duel, s.invite = K.DuelOpp ~= nil and K.DuelOpp(me) ~= nil, top ~= nil and top.id == "duel_invite" -- (he has 15 s to answer)
	s.enemy = K.StanceMode ~= nil and me.GetKS_bmode ~= nil and K.StanceMode(me) == 1
	s.load = K.TownVeil ~= nil and K.TownVeil() > 0
	s.menu = K.SetMenuOpen ~= nil and K.SetMenuOpen() or K.ItemsMenuOpen ~= nil and K.ItemsMenuOpen()
	if panel then
		s.hit = hitAt ~= nil and hitAt > ui.openedAt
		return s
	end
	s.hit = hitAt ~= nil and now - hitAt < HIT
	s.menu = s.menu or K.AbilMenuOpen ~= nil and K.AbilMenuOpen() or gui.IsGameUIVisible() or vgui.CursorVisible() or IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible()
	s.engine = K.EngineMoves ~= nil and K.EngineMoves(me)
	s.board = K.BoardMode ~= nil and K.BoardMode(me) ~= nil
	local pad = not (num("kh2sora_debug_nopad") ~= 0) and K.Pad and K.Pad.Read() or nil
	s.held = pad ~= nil and pad.buttons ~= 0
	for k = 1, LAST_KEY do -- the scoreboard, the microphone, the physics gun: what is held would hang when the page takes the keys
		if not LOCKS[k] and input.IsButtonDown(k) then s.held = true break end
	end
	s.ground, s.still = me:IsOnGround(), mode == "idle" and me:GetVelocity():Length2D() < SLOW
	return s
end

-- ---------------------------------------------------------------- what the cards may say
local built -- what this PC's build has: it stays as it is
local function own()
	if built then return built end
	local has = KH2Sora.HasFile or function() return false end
	local function there(t) for _, v in pairs(t or {}) do if v then return true end end return false end
	built = { roxas = Character.has(has), costumes = KH2Sora.CostumesBuilt ~= nil and there(KH2Sora.CostumesBuilt()), board = KH2Sora.BoardsBuilt ~= nil and there(KH2Sora.BoardsBuilt()) }
	return built
end
local function bind(command) return input.LookupBinding(command, true) end
local function drives() -- is there a form he can take
	if num("kh2sora_feature_drive") == 0 or not KH2Sora.DriveRows then return false end
	for _, r in ipairs(KH2Sora.DriveRows()) do if r.why ~= "nobuild" then return true end end
	return false
end
local function layout() return str(KH2Sora.LAYOUT_CVAR or "kh2sora_layout"):lower() == "west" and "west" or "jp" end
local function device()
	local test = str("kh2sora_test_padname")
	return Glyph.device(KH2Sora.InputDevice, test ~= "" and test or KH2Sora.PadName and KH2Sora.PadName())
end
local function environment()
	local K, me = KH2Sora, LocalPlayer()
	local has, Hud, on, b = K.HasFile or function() return false end, K.Hud or {}, K.HudOn ~= nil and K.HudOn(), own()
	local e = { dev = device(), pad = K.PadName ~= nil and K.PadName() ~= nil, engine = K.EnginePad ~= nil and K.EnginePad(), layout = layout(), bind = bind,
		who = K.CharacterOf and K.CharacterOf(me) or "sora", menu = on and Hud.ok2 == true, attack = num("kh2sora_feature_combat") ~= 0,
		guard = num("kh2sora_feature_guard") ~= 0, roll = num("kh2sora_feature_roll") ~= 0 and K.RollLevel ~= nil and K.RollLevel(me) > 0, magic = K.MagicOn ~= nil and K.MagicOn(),
		abil = on and Hud.ok4 == true and me:GetNW2String("kh2sora_abil", "") ~= "", items = K.ItemsOn ~= nil and K.ItemsOn(), blades_locked = num("kh2sora_keyblade_lock") ~= 0,
		roxas = b.roxas, drive = drives(), drive_full = num("kh2sora_drive_always") ~= 0, friends = not game.SinglePlayer(), bosses = {} }
	e.lock = e.attack and num("kh2sora_feature_lockon") ~= 0
	e.costumes, e.board = b.costumes and num("kh2sora_feature_costumes") ~= 0, b.board and num("kh2sora_feature_board") ~= 0
	e.music = num("kh2sora_feature_music") ~= 0 and (not K.MusicSets or #K.MusicSets() > 0)
	if K.KbOn and K.KbOn() and K.KbPickList then e.blades = #K.KbPickList() end
	if e.magic then
		local list = Magic.shortcuts(str("kh2sora_magic_shortcuts"), num("kh2sora_feature_magic2") ~= 0)
		for i = 1, 4 do if list[i] and not e.spell then e.spell, e.spell_at = K.SpellName and K.SpellName(list[i]) or Magic.name(list[i], 1), i end end
	end
	if num("kh2sora_feature_bosses") ~= 0 then
		for _, f in ipairs(BossPage.fights(g2("kh2sora_boss_list"), false)) do
			if has("models/kh2sora/boss/" .. f.name .. ".mdl") then e.bosses[#e.bosses + 1] = f.label end
		end
		local may = game.SinglePlayer() or me:IsAdmin() or me.IsListenServerHost ~= nil and me:IsListenServerHost() -- (as cl_setmenu.lua)
		e.boss_may = not BossPage.refused(g2("kh2sora_boss_who"), may)
	end
	local admin = game.SinglePlayer() or me:IsAdmin() or me.IsListenServerHost ~= nil and me:IsListenServerHost()
	e.enemies = g2("kh2sora_enemy_list") ~= "" and not MobPage.refused(g2("kh2sora_enemy_who"), admin) -- (sv_mob.lua: empty while they are switched off)
	local most = GetConVar("sbox_maxnpcs")
	e.npcs = game.SinglePlayer() or not most or num("sbox_maxnpcs") > 0
	if num("kh2sora_feature_town") ~= 0 and has("lua/" .. Town.rel("tt04")) then -- the Sandlot
		e.town = game.GetMap() == Town.MAP and "here" or has("maps/" .. Town.MAP .. ".bsp") and "map" or nil
		e.tram = num("kh2sora_feature_townareas") ~= 0 and has("lua/" .. Town.rel("tt07")) -- Tram Common
	end
	return e
end
local function refresh(now)
	local sig = device() .. layout()
	if not now and sig == ui.sig and RealTime() < ui.nextAt then return end
	ui.sig, ui.nextAt = sig, RealTime() + AGAIN
	ui.env = environment()
	ui.cards = W.cards(ui.env)
end

-- ---------------------------------------------------------------- open / close
local WHERE = "The welcome is in the GMODHearts settings, page Sora: Show the welcome."
local TELL = { enemy = "An enemy is near!", hit = "Somebody hit you!", invite = "Somebody invites you to a duel!" }

local function close(why)
	if not panel then return end
	local p = panel
	panel = nil
	if IsValid(p) then p:Remove() end
	if KH2Sora.TakeLivePress then KH2Sora.TakeLivePress() end -- the press that closes it is not the game's
	Gate.close(KH2Sora.PadGate, ui.held or 0)
	KH2Sora.Log("WELCOME close why=%s", why)
end
-- has this PC no Sora of its own. (Alone in his own game the server has none either and leaves him his old figure, which is no stand-in: seen live)
local function standIn(me)
	return KH2Sora.HasFile ~= nil and not KH2Sora.HasFile(NoBuild.MODEL) or KH2Sora.StandIn ~= nil and IsValid(me) and KH2Sora.StandIn(me)
end
local function finish(line) -- he has had it
	if not due or standIn(LocalPlayer()) then return end
	due = false
	mark("1")
	if line then KH2Sora.OwnLine(line) end
end

local makePanel
local function open(src, by)
	if panel then return end
	if KH2Sora.ItemPickDrop then KH2Sora.ItemPickDrop() end
	hand, ui.hot, ui.held, ui.openedAt = by, {}, ui.held or 0, RealTime()
	if by then ui.st = W.new() end
	ui.skipPad, ui.st.skip, ui.st.hint = nil, 0, 0
	ev, repX, built, ui.typed = {}, { wait = true }, nil, nil -- wait: what is held right now chooses nothing
	refresh(true)
	Gate.open(KH2Sora.PadGate)
	panel = makePanel()
	play("submenu")
	KH2Sora.Log("WELCOME open src=%s", src)
end

concommand.Add("kh2sora_welcome", function(_, _, args)
	local me, menu = LocalPlayer(), args and args[1] == "menu" -- the settings' button: that page has just gone
	if panel then
		play("cancel")
		close("cmd")
		return finish()
	end
	if not IsValid(me) then return end
	local now = look(me)
	local why = not now.sora and "notsora" or not now.alive and "dead" or (KH2Sora.AbilMenuOpen() or KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen()) and "page"
		or not menu and (gui.IsGameUIVisible() or vgui.CursorVisible()) and "cursor" or nil
	if why then return KH2Sora.Log("WELCOME refused why=%s", why) end
	hitAt = nil
	open(menu and "menu" or "cmd", true)
end, nil, "GMODHearts: the three cards for new players, open / close")

-- live tests (kh2sora_debug_tools 1): first = this PC is a new player's ; card <1..3> ; device keyboard|pad
concommand.Add("kh2sora_dbg_welcome", function(_, _, args)
	if num("kh2sora_debug_tools") == 0 then return KH2Sora.Log("debug: ERROR kh2sora_dbg_welcome refused: kh2sora_debug_tools is 0") end
	if args[1] == "first" then
		close("test")
		file.Delete(MARK)
		marked = nil
		due, forced, calm, cuts, ui.st = true, true, {}, {}, W.new()
	elseif args[1] == "card" and tonumber(args[2] or "") then
		ui.st.card = math.max(1, math.min(3, math.floor(tonumber(args[2]))))
	elseif args[1] == "device" and args[2] then
		KH2Sora.InputDevice = args[2]
	else
		return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_welcome first | card <1..3> | device keyboard|pad")
	end
	KH2Sora.Log("debug: welcome %s %s", args[1], args[2] or "")
end)

-- by itself: only for somebody who has it to come
local nextLook, lookedAt, since = 0, nil, nil
hook.Add("Think", "kh2sora_welcome", function()
	if not due or panel or RealTime() < nextLook then return end
	local now = RealTime()
	local dt = lookedAt and math.min(now - lookedAt, 2 * STEP) or 0
	nextLook, lookedAt = now + STEP, now
	local me = LocalPlayer()
	if not IsValid(me) or not KH2Sora.IsSora(me) or not forced and num("kh2sora_live_enable") ~= 0 then since = nil return end
	since = since or now
	local none = standIn(me)
	local is = none and "nobuild" or "wait" -- (should the map change before he has seen it, or Setup run)
	if marked ~= is and now - since >= SETTLED then mark(is) end
	if W.calm(calm, not none and W.wait(look(me)) == nil, dt) then
		calm = {}
		open((cuts.n or 0) > 0 and "again" or "first", false)
	end
end)

-- ---------------------------------------------------------------- the panel: keys, mouse
local KEYS = { [KEY_ENTER] = "confirm", [KEY_PAD_ENTER] = "confirm", [KEY_SPACE] = "confirm", [KEY_BACKSPACE] = "skip", [KEY_Q] = "prev", [KEY_E] = "next",
	[KEY_LEFT] = "left", [KEY_A] = "left", [KEY_RIGHT] = "right", [KEY_D] = "right" }
local paint

function makePanel()
	local p = vgui.Create("EditablePanel")
	panelW, panelH = ScrW(), ScrH()
	p:SetPos(0, 0)
	p:SetSize(panelW, panelH)
	p:MakePopup()
	function p:OnKeyCodePressed(k)
		if KH2Sora.PadKey and KH2Sora.PadKey(k) then return end
		KH2Sora.InputDevice = "keyboard"
		if input.LookupKeyBinding(k) == "kh2sora_welcome" then ev.shut = true elseif KEYS[k] then ev[KEYS[k]] = true end
	end
	function p:OnMousePressed(b)
		if b ~= MOUSE_LEFT then
			ev.prev = b == MOUSE_RIGHT or nil
			return
		end
		local x, y = gui.MousePos()
		for i = #ui.hot, 1, -1 do
			local h = ui.hot[i]
			if x >= h.x0 and x <= h.x1 and y >= h.y0 and y <= h.y1 then
				ev[h.ev] = h.arg or true
				if h.ev ~= "pick" then KH2Sora.InputDevice = "keyboard" end -- (that choice is for his pad: its page stays)
				return
			end
		end
	end
	function p:Paint(w, h) paint(w, h) end
	return p
end

-- Esc: GMod asks before it shows its menu (GM:OnPauseMenuShow, false = do not)
hook.Add("OnPauseMenuShow", "kh2sora_welcome", function()
	if not panel then return end
	if ev.skip then -- the last one is still waiting: something breaks before the page can read it, every frame
		close("esc")
		finish(WHERE)
	else
		ev.skip = true
	end
	return false
end)

-- the pad's skip button must be held; let go or no longer that button (the scheme has changed): from the beginning
local function skipping(held, new, button)
	if band(new, button) ~= 0 then
		ui.skipPad = button
		if band(held, button) == 0 then W.tap(ui.st) end
	elseif ui.skipPad ~= button or band(held, button) == 0 then
		ui.skipPad = nil
	end
	return W.skip(ui.st, ui.skipPad ~= nil and band(held, button) ~= 0, FrameTime())
end

function KH2Sora.WelcomeThink(held, new, x, _, dev)
	if not panel then return end
	if not IsValid(panel) then return close("off") end
	ui.held = held
	local me = LocalPlayer()
	local why = IsValid(me) and W.danger(look(me), hand) or not IsValid(me) and "off"
	if why then
		close(why)
		if hand or not due then return finish() end -- (his own choice: not again by itself)
		if W.cut(cuts) then
			if TELL[why] then KH2Sora.OwnLine(TELL[why] .. " The welcome comes back when it is quiet.") end
			return
		end
		return finish(WHERE)
	end
	if ScrW() ~= panelW or ScrH() ~= panelH then -- another resolution
		panelW, panelH = ScrW(), ScrH()
		panel:SetSize(panelW, panelH)
	end
	if gui.IsGameUIVisible() then held, new, x, repX = 0, 0, 0, { wait = true } end -- GMod's menu or console is in front
	if dev and held ~= 0 then
		if device() == "kb" then new, x, repX = 0, 0, { wait = true } end -- the page shows keys still: he cannot know what this button does
		KH2Sora.InputDevice = dev
	end
	local R = Btn.roles(layout())
	if band(new, R.confirm) ~= 0 then ev.confirm = true end
	if band(new, B_L1) ~= 0 then ev.prev = true end
	if band(new, B_R1) ~= 0 then ev.next = true end
	local all = bor(held, new)
	local d = Page.held(repX, ((band(all, B_RIGHT) ~= 0 or x >= STICK_ON) and 1 or 0) - ((band(all, B_LEFT) ~= 0 or x <= -STICK_ON) and 1 or 0), FrameTime())
	if d ~= 0 and not ui.leant then ev[d > 0 and "right" or "left"] = true end -- one step a push
	ui.leant = band(all, bor(B_LEFT, B_RIGHT)) ~= 0 or math.abs(x) >= STICK_ON
	if ev.shut then
		play("cancel")
		close("key")
		return finish()
	end
	if skipping(held, new, R.cancel) then ev.skip = true end
	refresh()
	local e = ev
	ev = {}
	local out = W.route(ui.st, ui.cards, e)
	play(out.sound)
	if out.layout then RunConsoleCommand(KH2Sora.LAYOUT_CVAR or "kh2sora_layout", out.layout) end
	if out.close then
		close(out.close)
		finish(out.close == "skip" and WHERE or nil)
	end
end

-- ---------------------------------------------------------------- drawing. In px of a 1920 x 1080 screen, as cl_setmenu.lua
local D = KH2Sora.SetDraw
local X, Y = D.x, D.y
local S, KIT = 1, "plain"
local WHITE, SOFT, YELLOW, BLUE, LINE = { 235, 235, 235 }, { 175, 200, 255 }, { 255, 226, 100 }, { 31, 95, 232 }, { 127, 176, 255 }
local INSIDE, DARK, RIM = { 4, 12, 48, 250 }, { 35, 38, 58 }, { 223, 230, 255 }

local function hot(x, y, w, h, name, arg)
	ui.hot[#ui.hot + 1] = { x0 = X(x), y0 = Y(y), x1 = X(x + w), y1 = Y(y + h), ev = name, arg = arg }
end
local function poly(c, ...) -- x, y, x, y ..: a convex shape, whichever way round
	local p, a, sum = { ... }, {}, 0
	local n = #p / 2
	for i = 1, n do
		local j = i % n + 1
		sum = sum + p[2 * i - 1] * p[2 * j] - p[2 * j - 1] * p[2 * i]
	end
	for i = 1, n do
		local k = sum > 0 and i or n + 1 - i -- (GMod draws only what goes clockwise on the screen)
		a[i] = { x = X(p[2 * k - 1]), y = Y(p[2 * k]) }
	end
	draw.NoTexture()
	surface.SetDrawColor(c[1], c[2], c[3], 255)
	surface.DrawPoly(a)
end
local function bar(c, x0, y0, x1, y1, t) -- a line t thick
	local dx, dy = x1 - x0, y1 - y0
	local l = math.sqrt(dx * dx + dy * dy)
	local nx, ny = -dy / l * t / 2, dx / l * t / 2
	poly(c, x0 + nx, y0 + ny, x1 + nx, y1 + ny, x1 - nx, y1 - ny, x0 - nx, y0 - ny)
end
local function disc(x, y, r, c) D.pill(x - r, y - r, 2 * r, 2 * r, c) end

-- one button, its left edge at x, its middle at y -> its width. draw = false: only the width
local ICON = 72
local white = { 1, 1, 1, 1 }
local FACES = { -- our own round buttons
	ps_circle = function(x, y) disc(x, y, 18, { 255, 123, 134 }); disc(x, y, 13, DARK) end,
	ps_cross = function(x, y) local c = { 134, 180, 255 }; bar(c, x - 14, y - 14, x + 14, y + 14, 6); bar(c, x - 14, y + 14, x + 14, y - 14, 6) end,
	ps_square = function(x, y) D.rect(x - 15, y - 15, 30, 30, { 245, 154, 216 }); D.rect(x - 10, y - 10, 20, 20, DARK) end,
	ps_triangle = function(x, y) poly({ 111, 224, 176 }, x, y - 20, x + 20, y + 14, x - 20, y + 14); poly(DARK, x, y - 9, x + 11, y + 9, x - 11, y + 9) end,
	xb_a = { "A", { 139, 227, 107 } }, xb_b = { "B", { 255, 123, 107 } }, xb_x = { "X", { 123, 184, 255 } }, xb_y = { "Y", { 255, 217, 94 } },
}
local function mouse(x, y, id)
	D.pill(x, y - 33, 48, 66, RIM)
	D.pill(x + 3, y - 30, 42, 60, KIT == "kh2" and DARK or { 243, 245, 255 })
	local on = KIT == "kh2" and { 205, 80, 60 } or BLUE
	if id == "mouse_w" then return D.pill(x + 18, y - 22, 12, 24, on) end
	local cx = x + 24
	local p, side = { cx, y - 4, cx, y - 30 }, id == "mouse_l" and -1 or 1
	for i = 0, 6 do
		local a = math.rad(i * 15)
		p[#p + 1], p[#p + 2] = cx + side * math.sin(a) * 21, y - 9 - math.cos(a) * 21
	end
	p[#p + 1], p[#p + 2] = cx + side * 21, y - 4
	poly(on, unpack(p))
end
local function cross(x, y) -- the D-pad, up and down lit
	for i, c in ipairs({ RIM, DARK }) do
		local k = (i - 1) * 4
		D.rect(x + 22 + k, y - 32 + k, 24 - 2 * k, 64 - 2 * k, c)
		D.rect(x + 2 + k, y - 12 + k, 64 - 2 * k, 24 - 2 * k, c)
	end
	poly(YELLOW, x + 34, y - 25, x + 41, y - 13, x + 27, y - 13)
	poly(YELLOW, x + 34, y + 25, x + 41, y + 13, x + 27, y + 13)
end
local CAPS = { ESCAPE = "Esc", ENTER = "Enter", SPACE = "Space", SHIFT = "Shift", RSHIFT = "Shift", CTRL = "Ctrl", RCTRL = "Ctrl", ALT = "Alt", RALT = "Alt", BACKSPACE = "Backspace", TAB = "Tab" }
local function button(id, x, y, show)
	local Hud = KH2Sora.Hud
	local ic, sheet = KIT == "kh2" and Hud.data.icons, KIT == "kh2" and Hud.data.sheets.icon
	if ic then
		local pc = sheet.h / (sheet.scale or 1) / ic.cell[2] > 8 -- the disc's sheet has seven rows, with the few this mod has needed until now
		local cell = W.cell(id, ic.buttons, pc, ui.env.dev)
		if cell then
			if show then
				local cw, ch = ic.cell[1], ic.cell[2]
				local u, v = (cell % ic.cols) * cw, math.floor(cell / ic.cols) * ch
				-- (without the last column and row of the cell: the sheet has a stray edge there)
				KH2Sora.HudDraw.poly(Hud.mats.icon, sheet, HudClip.rect(0, 0, cw - 1, ch - 1, u, v, u + cw - 1, v + ch - 1), X(x), Y(y - ICON / 2), ICON / cw * S, white, 0)
			end
			return ICON
		end
	end
	if FACES[id] then
		if show then
			disc(x + 33, y, 33, RIM)
			disc(x + 33, y, 29, DARK)
			local f = FACES[id]
			if type(f) == "function" then f(x + 33, y) else D.say(x + 33, y - 20, f[1], f[2], 0.84, "mid") end
		end
		return 66
	elseif id == "dpad" then
		if show then cross(x, y) end
		return 68
	elseif id:sub(1, 6) == "mouse_" then
		if show then mouse(x, y, id) end
		return 48
	end
	local k = id:match("^key:(.+)$")
	local t = k and (CAPS[k] or k) or id
	local w = math.max(62, D.width(t, 0.6) + 34)
	if show then
		if k and KIT ~= "kh2" then
			D.round(x, y - 31, w, 62, 12, { 159, 171, 216 })
			D.round(x, y - 31, w, 55, 12, { 243, 245, 255 })
			D.say(x + w / 2, y - 19, t, { 26, 32, 80 }, 0.6, "mid")
		else
			D.round(x, y - 29, w, 58, 15, RIM)
			D.round(x + 4, y - 25, w - 8, 50, 12, DARK)
			D.say(x + w / 2, y - 16, t, WHITE, 0.6, "mid")
		end
	end
	return w
end
local PLUS = 34
local function buttons(ids, right, y) -- side by side, they end at `right`
	local w = 0
	for i, id in ipairs(ids) do w = w + button(id, 0, 0, false) + (i > 1 and PLUS or 0) end
	local x = right - w
	for i, id in ipairs(ids) do
		if i > 1 then
			D.say(x + PLUS / 2, y - 18, "+", WHITE, 0.7, "mid")
			x = x + PLUS
		end
		x = x + button(id, x, y, true)
	end
end

local PICS = { -- 80 x 80, ours
	form = function(x, y)
		disc(x + 38, y + 38, 38, { 255, 243, 207 })
		disc(x + 38, y + 38, 33, { 255, 150, 50 })
		local function at(i, r) local a = math.rad(i * 36 - 90); return x + 38 + math.cos(a) * r, y + 39 + math.sin(a) * r end
		local inner = {}
		for i = 0, 4 do
			local ax, ay = at(2 * i - 1, 10.5)
			local bx, by = at(2 * i, 27)
			local cx, cy = at(2 * i + 1, 10.5)
			poly({ 255, 243, 207 }, ax, ay, bx, by, cx, cy)
			inner[#inner + 1], inner[#inner + 2] = ax, ay
		end
		poly({ 255, 243, 207 }, unpack(inner))
	end,
	boss = function(x, y) -- two crossed blades
		for _, k in ipairs({ 1, -1 }) do
			local cx = x + 38
			bar(RIM, cx - 27 * k, y + 64, cx + 30 * k, y + 8, 9)
			bar({ 255, 215, 90 }, cx - 29 * k, y + 48, cx - 11 * k, y + 66, 7)
		end
	end,
	town = function(x, y) -- the station in the evening sun
		disc(x + 38, y + 40, 30, { 255, 182, 92 })
		local c = { 160, 82, 45 }
		D.rect(x + 4, y + 46, 70, 28, c)
		D.rect(x + 16, y + 30, 46, 20, c)
		D.rect(x + 30, y + 16, 18, 16, c)
		poly(c, x + 39, y + 2, x + 51, y + 17, x + 27, y + 17)
		disc(x + 39, y + 38, 7, { 255, 226, 150 })
	end,
	board = function(x, y)
		D.pill(x, y + 34, 78, 13, { 90, 150, 255 })
		bar({ 90, 150, 255 }, x + 4, y + 40, x - 4, y + 28, 10)
		bar({ 90, 150, 255 }, x + 74, y + 40, x + 82, y + 28, 10)
		disc(x + 18, y + 56, 9, RIM)
		disc(x + 60, y + 56, 9, RIM)
	end,
	enemy = function(x, y) -- a small dark one with yellow eyes
		bar({ 60, 50, 110 }, x + 24, y + 26, x + 8, y + 2, 7)
		bar({ 60, 50, 110 }, x + 52, y + 26, x + 68, y + 2, 7)
		disc(x + 38, y + 44, 31, { 60, 50, 110 })
		disc(x + 27, y + 42, 9, YELLOW)
		disc(x + 49, y + 42, 9, YELLOW)
	end,
}

local function lines(t, x, y, c, sc, w, max, step)
	local l = D.wrap(t, sc, w, max)
	for i = 1, #l do D.say(x, y + (i - 1) * step, D.fit(l[i], sc, w), c, sc) end
	return #l
end

local function drawPick(p)
	local x = D.say(214, 290, p.q, SOFT, 0.7) + 34
	for _, o in ipairs(p.options) do
		local on = o[1] == p.on
		local w = D.width(o[2], 0.7) + 68
		D.pill(x, 279, w, 60, on and { 255, 255, 255 } or { 70, 110, 220 })
		D.pill(x + 3, 282, w - 6, 54, on and BLUE or { 10, 26, 102 })
		D.say(x + w / 2, 291, o[2], on and YELLOW or WHITE, 0.7, "mid")
		hot(x, 279, w, 60, "pick", o[1])
		x = x + w + 24
	end
end
local function drawCells(card, two) -- two = side by side, else below each other
	for i, c in ipairs(card.cells) do
		local col, row = two and (i - 1) % 2 or 0, two and math.floor((i - 1) / 2) or i - 1
		local y, right, room = 436 + row * 168, two and 420 + col * 800 or 500, two and 470 or 1190
		buttons(c.keys, right, y)
		D.say(right + 28, y - 46, D.fit(c.title, 0.94, room), WHITE, 0.94)
		lines(c.sub, right + 28, y + 2, SOFT, 0.7, room, 2, 36)
	end
end
local function drawTiles(card)
	local n, gap = #card.tiles, 34
	local w = (1492 - 2 * gap) / 3
	local x = 214 + (1492 - n * w - (n - 1) * gap) / 2
	for _, t in ipairs(card.tiles) do
		D.round(x, 300, w, 470, 20, { 70, 110, 220 })
		D.round(x + 3, 303, w - 6, 464, 18, { 10, 26, 102 })
		PICS[t.pic](x + 34, 330)
		D.say(x + 34, 428, D.fit(t.title, 0.88, w - 60), YELLOW, 0.88)
		lines(t.text, x + 34, 486, WHITE, 0.76, w - 62, 6, 42)
		x = x + w + gap
	end
end

function paint(w, h)
	S = D.begin(w, h)
	KIT = D.look()
	ui.hot = {}
	local card, env = ui.cards[ui.st.card], ui.env
	surface.SetDrawColor(0, 0, 10, 170)
	surface.DrawRect(0, 0, w, h)
	-- the bands above and below, as the settings
	surface.SetDrawColor(0, 0, 52, 253)
	surface.DrawRect(0, 0, w, math.ceil(Y(130)))
	surface.DrawRect(0, math.floor(Y(968)), w, h)
	local line = KIT == "kh2" and { 0, 0, 225 } or { 70, 110, 220 }
	D.band(130, 7, line)
	D.band(961, 7, line)
	local head, red = "Welcome to GMODHearts", { 130, 0, 0, 245 }
	local hw = D.width(head, 0.8) + 90
	if KIT == "kh2" then
		D.round(101, 33, hw - 16, 62, 24, red)
		D.nine(D.bevel, 96, 28, hw, 80, 30, 1.48, 0.7, 0.7)
	else
		D.pill(96, 32, hw - 12, 66, red)
	end
	D.say(140, 44, head, WHITE, 0.8)

	if KIT == "kh2" then D.frame(150, 168, 1628, 772, INSIDE) else
		D.round(150, 172, 1620, 760, 22, LINE)
		D.round(153, 175, 1614, 754, 20, INSIDE)
	end
	D.say(214, 212, card.title, WHITE, 1.08)
	if card.pick then drawPick(card.pick) elseif card.sub then lines(card.sub, 214, 290, SOFT, 0.7, 1490, 1, 36) end
	if card.tiles then drawTiles(card) else drawCells(card, ui.st.card == 1) end
	if card.note then D.say(214, 786, D.fit(card.note, 0.7, 1490), YELLOW, 0.7) end
	if card.foot then D.say(214, card.note and 836 or 822, D.fit(card.foot, 0.66, 1490), SOFT, 0.66) end

	-- below: the two buttons and where he is
	local R, y = Btn.roles(env.layout), 1024
	local face = { [0x1] = env.dev == "ps" and "ps_cross" or "xb_a", [0x2] = env.dev == "ps" and "ps_circle" or "xb_b" }
	local kb = env.dev == "kb"
	local no, yes = kb and "key:ESCAPE" or face[R.cancel], kb and "key:ENTER" or face[R.confirm]
	local x0 = 96 + button(no, 96, y, true) + 18
	local e = D.say(x0, y - (kb and 17 or 24), kb and "Skip all" or "Hold: skip all", not kb and W.hinted(ui.st) and YELLOW or WHITE, 0.72)
	if not kb then D.pill(x0, y + 18, e - x0, 10, { 40, 50, 110 }) end -- fills while it is held
	if not kb and ui.st.skip * (e - x0) >= 10 then D.pill(x0, y + 18, (e - x0) * ui.st.skip, 10, YELLOW) end
	hot(86, 980, e - 66, 88, "skip")
	local word = ui.st.card == #ui.cards and "Play!" or "Next"
	local ww, bw = D.width(word, 0.72), button(yes, 0, 0, false)
	button(yes, 1824 - ww - 18 - bw, y, true)
	D.say(1824 - ww, y - 17, word, WHITE, 0.72)
	hot(1804 - ww - 18 - bw, 980, ww + bw + 58, 88, "confirm")
	for i = 1, #ui.cards do
		local x = 960 + (i - (#ui.cards + 1) / 2) * 48
		disc(x, y, 12, i == ui.st.card and YELLOW or LINE)
		if i ~= ui.st.card then disc(x, y, 9, { 0, 0, 52 }) end
		hot(x - 24, y - 30, 48, 60, "go", i)
	end
end
