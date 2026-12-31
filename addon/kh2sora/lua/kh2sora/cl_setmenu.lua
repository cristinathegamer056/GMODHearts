-- The GMODHearts settings screen, client (decided, 2026-12-19; our notes). What stands on it and
-- what a press does: core/setmenu.lua. Here: opening, pad / keys / mouse, sending, drawing.
--   opens: the Utilities page's big button, the command kh2sora_settings (bind it), OPTIONS / Menu HELD on the pad (a short press stays
--     the ability screen: cl_abilmenu.lua calls KH2Sora.SetMenuOptions). Also as no Sora, dead, and without a KH2 build
--   looks: KH2's pause menu from this PC's own build (PC or PS2: the camp sheet and the menu letters of KH2Sora.Hud, ok4);
--     plain shapes and letters of our own without one, or with kh2sora_test_plainmenu 1
--   pad: D-pad / left stick, L1 / R1 = page, the layout's confirm and cancel, Triangle / Y or OPTIONS = close, Square / X = reset
--   keys: arrows or W A S D, Q / E = page, Enter / Space, Backspace / Esc = back, R = reset, Tab or F = search; the mouse does all of it
--   While it is open the game sees an idle pad (KH2Sora.PadGate) and an idle command (KH2Sora.AbilMenuOpen() is true); the world runs on
-- A slider's new value is sent when it has stood still for SEND_AFTER. Logs "kh2sora: SETTINGS open src=pad|cmd|menu look=kh2|plain",
--   "SETTINGS close why=..", "SETTINGS refused why=cursor", "SETTINGS send <command>", "SETTINGS reset <page> <n>"
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local Character = include("kh2sora/core/character.lua")
local M = include("kh2sora/core/setmenu.lua")
local Gate = include("kh2sora/core/padgate.lua")
local Btn = include("kh2sora/core/buttons.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Page = include("kh2sora/core/abilpage.lua")
local HudClip = include("kh2sora/core/hudclip.lua")
local KH2Text = include("kh2sora/core/kh2text.lua")
local MenuStyle = include("kh2sora/core/menustyle.lua")
local Board = include("kh2sora/core/board.lua")
local GestureMenu = include("kh2sora/core/gesturemenu.lua")
assert(GestureMenu and Board and M and Gate and Btn and Glyph and Page and HudClip and KH2Text and MenuStyle, "kh2sora: a settings screen core file did not load")

local SEND_AFTER = 0.35 -- s (longer than a held direction waits for its first repeat)
local PEND_MAX = 1.5 -- s a new value is shown while the server has not answered
local STICK_ON = 0.5 -- as cl_abilmenu.lua
local B_SQUARE, B_TRI, B_L1, B_R1, B_OPT, B_UP, B_DOWN, B_LEFT, B_RIGHT = 0x0004, 0x0008, 0x0010, 0x0020, 0x0100, 0x1000, 0x2000, 0x4000, 0x8000 -- cl_pad.lua Pad.BTN
local band, bor = bit.band, bit.bor

local cvPlain = CreateClientConVar("kh2sora_test_plainmenu", "0", false, false, "TEST ONLY: 1 = the settings screen as without a KH2 build", 0, 1)

local ui = { st = M.new(), rows = M.rows(), hot = {} }
KH2Sora.SetPage = ui -- for the tests
local panel, entry
local ev, repY, repX = {}, {}, {}

local function play(name)
	if name and KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end
function KH2Sora.SetMenuOpen() return panel ~= nil end

-- ---------------------------------------------------------------- what the rows ask for
local cvs = {}
local function cv(name)
	local c = cvs[name]
	if not c then
		c = GetConVar(name)
		cvs[name] = c
	end
	return c
end
local env = { layout = KH2Sora.LAYOUT_CVAR } -- (cl_pad.lua: another one without the controller module)
KH2Sora.SetMenuEnv = env -- for the tests
function env.str(name)
	local c = cv(name)
	return c and c:GetString() or ""
end
function env.def(name)
	local c = cv(name)
	return c and c:GetDefault() or nil
end
env.songs = function() return KH2Sora.OwnSongList and KH2Sora.OwnSongList() or {} end
env.song_test = function() return KH2Sora.OwnSongTesting and KH2Sora.OwnSongTesting() end
env.form_blades = function(key) return KH2Sora.FormKeyblades and KH2Sora.FormKeyblades(key) or nil end

local function models() -- GMod's own list of player models; the chosen one is always in it
	local o, now, there = {}, env.str("kh2sora_standin_model"), false
	for name, path in pairs(player_manager and player_manager.AllValidModels and player_manager.AllValidModels() or {}) do
		if not path:find("kh2sora", 1, true) then
			o[#o + 1] = { path, name:sub(1, 1):upper() .. name:sub(2) }
			there = there or path == now
		end
	end
	if not there then o[#o + 1] = { now, now:match("([^/]+)%.mdl$") or now } end
	table.sort(o, function(a, b) return a[2] < b[2] end)
	return o
end
local function lists() -- what can only change while it is closed
	env.blades = KH2Sora.KbPickList and KH2Sora.KbPickList() or {}
	env.looks = {}
	for i, d in ipairs(MenuStyle.DEFS) do
		local rel = MenuStyle.rel(d.key)
		env.looks[i] = { key = d.key, label = d.label, here = rel == nil or file.Exists("lua/" .. rel, "GAME") }
	end
	env.models = models()
	env.roxas = KH2Sora.HasFile ~= nil and Character.has(KH2Sora.HasFile)
	env.form_clothes = env.roxas and KH2Sora.FormClothesBuilt ~= nil and KH2Sora.FormClothesBuilt()
	env.anti_form = KH2Sora.HasFile ~= nil and KH2Sora.HasFile("models/kh2sora/anti_body.mdl")
end
local hadMusic
local look
local function refresh()
	local me = LocalPlayer()
	local there = IsValid(me)
	env.may_switch = game.SinglePlayer() or there and me:IsSuperAdmin()
	env.may_set = game.SinglePlayer() or there and (me:IsAdmin() or me.IsListenServerHost ~= nil and me:IsListenServerHost()) -- (as the server's commands)
	local tools = GetConVar("kh2sora_debug_tools")
	env.dev = tools ~= nil and tools:GetBool()
	env.sora = there and KH2Sora.IsSora(me) or false
	env.spike_tags = KH2Sora.NameTagsSpike and KH2Sora.NameTagsSpike() or nil
	env.other_mode = KH2Sora.NameTagsMode ~= nil and not KH2Sora.NameTagsMode()
	if not env.costumes and KH2Sora.CostumesBuilt and (tonumber(env.str("kh2sora_feature_costumes")) or 0) ~= 0 then env.costumes, env.roxas_outfits = KH2Sora.CostumesBuilt() end -- (no file asked for while it is off)
	env.boards, env.board_on, env.board_no = nil, nil, nil
	if (tonumber(env.str("kh2sora_feature_board")) or 0) ~= 0 then -- (nothing is read while the host has it off)
		env.boards = KH2Sora.BoardsBuilt and KH2Sora.BoardsBuilt() or nil
		env.board_on = there and KH2Sora.BoardMode ~= nil and KH2Sora.BoardMode(me) ~= nil
		local why = there and KH2Sora.BoardRefuse and KH2Sora.BoardRefuse(me)
		env.board_no = why and (Board.WHY[why] or Board.WHY.busy) or nil
	end
	env.gestures, env.gesture_no, env.gesture_last = nil, nil, nil
	if env.str("kh2sora_feature_gestures") == "1" and KH2Sora.GestureList then
		local why = KH2Sora.GestureWhy()
		env.gestures, env.gesture_no, env.gesture_last = KH2Sora.GestureList(), why and GestureMenu.line(why) or nil, KH2Sora.GestureLast()
	end
	env.kb_on = KH2Sora.KbOn ~= nil and KH2Sora.KbOn()
	env.held = env.kb_on and env.sora and KH2Sora.HeldKeyblade and KH2Sora.HeldKeyblade(me) or nil
	env.dead = there and not me:Alive()
	-- the page "Boss battles": what the server says of itself (sv_boss.lua), and me
	local g2 = GetGlobal2String
	env.bosses = g2 and g2("kh2sora_boss_list", "") or ""
	env.boss_who = g2 and g2("kh2sora_boss_who", "") or ""
	env.enemies, env.enemy_who = g2 and g2("kh2sora_enemy_list", "") or "", g2 and g2("kh2sora_enemy_who", "") or "" -- (sv_mob.lua)
	env.boss_fight = g2 ~= nil and g2("kh2sora_boss_on", "") == "1"
	local function fights(p) return p.GetNW2Float ~= nil and p:GetNW2Float("kh2sora_introt", 0) ~= 0 end -- (sv_boss.lua: from its start until he is out)
	env.boss_in, env.boss_others = env.boss_fight and there and (fights(me) or me:Alive() and KH2Sora.TownGoesUp ~= nil and KH2Sora.TownGoesUp()), false
	for _, p in ipairs(env.boss_fight and player.GetAll() or {}) do env.boss_others = env.boss_others or p ~= me and fights(p) end
	env.down = env.dead or there and KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0
	env.duel = there and KH2Sora.DuelOpp ~= nil and KH2Sora.DuelOpp(me) ~= nil
	-- the Sandlot's day (sv_town.lua)
	env.town_here = KH2Sora.Town ~= nil and (game.GetMap() == KH2Sora.Town.MAP or KH2Sora.TownArea() ~= nil)
	env.others_fight = false -- (as sv_town.lua fights(): any duel, any boss's scene)
	if env.town_here then
		for _, p in ipairs(player.GetAll()) do
			if KH2Sora.DuelOpp and KH2Sora.DuelOpp(p) or KH2Sora.InBossFight and KH2Sora.InBossFight(p) then env.others_fight = true break end
		end
	end
	env.town_days = g2 and g2("kh2sora_town_days", "") or ""
	env.no_screen = look() == "plain" and not cvPlain:GetBool() and "The ability screen is not in your build. Run Setup again."
		or there and me:GetNW2String("kh2sora_abil", "") == "" and "The server has not sent your abilities yet." or nil
	env.look_note = nil
	if KH2Sora.CMenuLook then -- the chosen look is there but could not be read
		local _, chosen, why = KH2Sora.CMenuLook()
		local d = why and MenuStyle.get(chosen)
		if d then env.look_note = d.label .. " could not be read from your build, so you see Twilight Town. Run Setup again." end
	end
	local music = env.str("kh2sora_feature_music") == "1"
	if music ~= hadMusic then -- read only while the host's switch is on (cl_music.lua)
		hadMusic = music
		env.sets = music and KH2Sora.MusicSets and KH2Sora.MusicSets() or {}
		env.field = music and KH2Sora.MusicSongs and KH2Sora.MusicSongs({ "field" }) or {}
		env.battle = music and KH2Sora.MusicSongs and KH2Sora.MusicSongs({ "boss", "battle" }) or {}
	end
end

-- ---------------------------------------------------------------- sending
local function run(cmds)
	for _, c in ipairs(cmds) do
		KH2Sora.Log("SETTINGS send %s", table.concat(c, " "))
		RunConsoleCommand(unpack(c))
	end
end
local function flush() -- a slider's value that still waits
	local p = ui.st.pend
	if p and p.later then
		p.later, p.at = nil, RealTime()
		run({ p.row.args(env, p.v) })
	end
end
local function pend(r, v, later)
	local p = ui.st.pend
	if p and p.id ~= r.id then flush() end
	ui.st.pend = { id = r.id, row = r, v = v, at = RealTime(), later = later }
end
local function pending()
	local p = ui.st.pend
	if not p then return end
	local age = RealTime() - p.at
	if p.later then
		if age >= SEND_AFTER and not ui.drag then flush() end
		return
	end
	local now = p.row.get(env)
	if now == p.v or type(now) == "number" and math.abs(now - p.v) < 1e-4 or age > PEND_MAX then ui.st.pend = nil end
end

-- ---------------------------------------------------------------- open / close
local function close(why)
	if not panel then return end
	flush()
	local p = panel
	panel, entry, ui.drag = nil, nil, nil
	if IsValid(p) then p:Remove() end
	if KH2Sora.TakeLivePress then KH2Sora.TakeLivePress() end -- the press that closes it is not the game's
	Gate.close(KH2Sora.PadGate, ui.held or 0)
	KH2Sora.Log("SETTINGS close why=%s", why)
end

function look() -- KH2's when this PC has the menu's parts
	local Hud = KH2Sora.Hud
	return not cvPlain:GetBool() and Hud ~= nil and Hud.ok4 == true and Hud.mats ~= nil and Hud.mats.camp ~= nil and "kh2" or "plain"
end

-- the server's answer to a call from here: the screen stays open and lies over our message box. It stands in the place of the row's help, while the cursor is on that row
local NOTE = 6 -- s (ours)
function KH2Sora.SetMenuNote(text, about) -- -> bool: it is shown here
	if not panel or about ~= "enemy" then return false end
	ui.note = { text = text, over = RealTime() + NOTE, cat = ui.st.cat, cur = ui.st.cur, query = ui.st.query }
	return true
end
local function note()
	local n, st = ui.note, ui.st
	if n and (RealTime() >= n.over or n.cat ~= st.cat or n.cur ~= st.cur or n.query ~= st.query) then ui.note, n = nil, nil end
	return n and n.text
end

local makePanel
local function open(src)
	if panel then return end
	if KH2Sora.ItemPickDrop then KH2Sora.ItemPickDrop() end
	local counts = ui.st.counts -- how many of each enemy: as he left it
	ui.st, ui.hot, ui.held, ui.note = M.new(), {}, ui.held or 0, nil
	ui.st.counts = counts
	ev, repY, repX = {}, { wait = true }, { wait = true } -- wait: what is held right now does not move the cursor
	hadMusic = nil
	lists()
	refresh()
	Gate.open(KH2Sora.PadGate)
	panel = makePanel()
	play("submenu")
	KH2Sora.Log("SETTINGS open src=%s look=%s", src, look())
end

local function covered() return gui.IsGameUIVisible() or vgui.CursorVisible() or KH2Sora.ItemsMenuOpen ~= nil and KH2Sora.ItemsMenuOpen() end

concommand.Add("kh2sora_settings", function(_, _, args)
	if panel then
		play("cancel")
		close("cmd")
	elseif args and args[1] == "menu" then -- the Utilities page's button: that menu goes first
		RunConsoleCommand("-menu")
		open("menu")
	elseif covered() then
		KH2Sora.Log("SETTINGS refused why=cursor")
	else
		open("cmd")
	end
end, nil, "GMODHearts settings: open / close (bind it to a key)")

-- L1 + View on a pad without our controller module (cl_pad.lua): opens, never closes, and never over another page
function KH2Sora.SetMenuPad()
	if panel or covered() or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return end
	open("pad")
end

local function pageOf(s) -- a page's key ("play") or its place
	for i, c in ipairs(M.CATS) do if c.key == s then return i end end
	return tonumber(s or "")
end
-- live tests (kh2sora_debug_tools 1): kh2sora_dbg_settings <page: sora, bosses, abil, screen, music, play, drive, features> <row> [search words] | time (twice)
concommand.Add("kh2sora_dbg_settings", function(_, _, args)
	if env.str("kh2sora_debug_tools") ~= "1" then return KH2Sora.Log("debug: ERROR kh2sora_dbg_settings refused: kh2sora_debug_tools is 0") end
	if args[1] == "time" then -- first call: starts; second: says
		if ui.clock then KH2Sora.Log("debug: settings paint %.2f ms over %d frames", ui.clock[1] / math.max(1, ui.clock[2]) * 1000, ui.clock[2]) end
		ui.clock = not ui.clock and { 0, 0 } or nil
		return
	end
	local c, n, st = pageOf(args[1]), tonumber(args[2] or ""), ui.st
	if not panel or not M.CATS[c or 0] or not n then return KH2Sora.Log("debug: ERROR usage, with the screen open: kh2sora_dbg_settings <page> <row> [search words]") end
	st.cat, st.cur, st.first, st.drop, st.query = c, n, 1, nil, table.concat(args, " ", 3)
	KH2Sora.Log("debug: settings page %s row %d search \"%s\"", M.CATS[c].key, n, st.query)
end)

-- the same for a guest's screen (live files reach it only through a ConVar): "<page> <row> [confirm | reset]" opens it there, "0" closes it
CreateClientConVar("kh2sora_test_settings", "0", false, false, "TEST ONLY (kh2sora_debug_tools 1): opens the settings screen at <page> <row>")
cvars.AddChangeCallback("kh2sora_test_settings", function(_, _, new)
	if env.str("kh2sora_debug_tools") ~= "1" then return end
	local a = string.Explode(" ", new)
	local c, n = pageOf(a[1]), tonumber(a[2] or "")
	if not M.CATS[c or 0] or not n then return close("test") end
	if not panel then open("test") end
	ui.st.cat, ui.st.cur, ui.st.first, ui.st.drop, ui.st.query = c, n, 1, nil, ""
	if a[3] == "confirm" or a[3] == "reset" then ev[a[3]] = true end
	KH2Sora.Log("debug: settings test %s", new)
end, "kh2sora_setmenu")

-- OPTIONS / Menu: -> "tap" when it was a short press (cl_abilmenu.lua opens the ability screen then); held = the settings
local optHold = {}
function KH2Sora.SetMenuOptions(new, held)
	local what = M.hold(optHold, band(new, B_OPT) ~= 0, band(held, B_OPT) ~= 0, RealTime())
	if covered() then return nil end
	if what == "hold" then open("pad") end
	return what == "tap"
end

-- ---------------------------------------------------------------- the panel: keys, mouse
local KEYS = { [KEY_ENTER] = "confirm", [KEY_PAD_ENTER] = "confirm", [KEY_SPACE] = "confirm", [KEY_BACKSPACE] = "cancel", [KEY_R] = "reset", [KEY_Q] = "prev", [KEY_E] = "next" }
local paint
local panelW, panelH

local function under() -- the topmost place the pointer is on
	local x, y = gui.MousePos()
	for i = #ui.hot, 1, -1 do
		local h = ui.hot[i]
		if x >= h.x0 and x <= h.x1 and y >= h.y0 and y <= h.y1 then return h, x end
	end
	return nil, x
end
local function slideTo(d, x) ev.to, ev.to_id = M.along(d.row, (x - d.bar0) / (d.bar1 - d.bar0)), d.row.id end

local function typing() return IsValid(entry) and entry:HasFocus() end
local function stopTyping() if typing() and IsValid(panel) then panel:RequestFocus() end end
local function stopByKey() -- that key is no press on the page
	stopTyping()
	ui.st.calm = nil
end

function makePanel()
	local p = vgui.Create("EditablePanel")
	panelW, panelH = ScrW(), ScrH()
	p:SetPos(0, 0)
	p:SetSize(panelW, panelH)
	p:MakePopup()
	function p:OnKeyCodePressed(k)
		if typing() then return end -- a key the search box passes on
		if not (KH2Sora.PadKey and KH2Sora.PadKey(k)) then KH2Sora.InputDevice = "keyboard" end
		if input.LookupKeyBinding(k) == "kh2sora_settings" then
			ev.shut = true
		elseif k == KEY_TAB then
			if IsValid(entry) then entry:RequestFocus() end
		elseif KEYS[k] then
			ev[KEYS[k]] = true
		end
	end
	function p:OnCursorMoved()
		local h, x = under()
		if ui.drag then return slideTo(ui.drag, x) end
		if h and h.row and not ui.st.drop then ev.hover, ev.hover_id = h.i, h.row.id end
		if h and h.drop then ev.drop = h.drop end
	end
	function p:OnMousePressed(b)
		KH2Sora.InputDevice = "keyboard"
		local h, x = under()
		stopTyping()
		if b == MOUSE_RIGHT then
			ev.cancel = true
		elseif b == MOUSE_LEFT then
			if ui.st.drop then
				if h and h.drop then ev.drop, ev.confirm = h.drop, true else ev.cancel = true end
			elseif h and h.row then
				ev.hover, ev.hover_id = h.i, h.row.id
				if h.row.kind == "slider" then
					if h.bar0 and x >= h.bar0 - 24 and x <= h.bar1 + 24 and not M.why(h.row, env) then
						ui.drag = h
						slideTo(h, x)
						p:MouseCapture(true)
					end
				elseif h.less and (x <= h.less or x >= h.more) and x <= h.end1 and x >= h.end0 then
					ev.side = x <= h.less and -1 or 1
				else
					ev.confirm = true
				end
			elseif h then
				ev[h.ev] = h.arg or true
			end
		end
	end
	function p:OnMouseReleased()
		if ui.drag then
			ui.drag = nil
			p:MouseCapture(false)
		end
	end
	function p:OnMouseWheeled(d) ev.wheel = (ev.wheel or 0) + d end
	function p:Paint(w, h)
		if not ui.clock then return paint(w, h) end
		local t0 = SysTime()
		paint(w, h)
		ui.clock[1], ui.clock[2] = ui.clock[1] + SysTime() - t0, ui.clock[2] + 1
	end

	entry = vgui.Create("DTextEntry", p) -- only its typing: the box and the letters are drawn by the page
	entry:SetPaintBackground(false)
	entry.Paint = function() end
	entry:SetUpdateOnType(true)
	entry.OnValueChange = function(_, v)
		local st = ui.st
		if v == st.query then return end
		st.query, st.cur, st.first, st.drop, st.armed = string.sub(v, 1, 40), 1, 1, nil, nil
	end
	entry.OnEnter = stopByKey
	entry.OnKeyCodeTyped = function(_, k)
		if k == KEY_TAB or k == KEY_DOWN or k == KEY_ENTER or k == KEY_PAD_ENTER then
			stopByKey()
			return true
		end
	end
	return p
end

local function key(...)
	for _, k in ipairs({ ... }) do if input.IsKeyDown(k) then return true end end
	return false
end

-- called every frame by cl_abilmenu.lua, which owns the pad's raw read: held / new buttons, the stick, the device
function KH2Sora.SetMenuThink(held, new, x, y, dev)
	if not panel then return end
	if not IsValid(panel) then return close("off") end
	ui.held = held
	if ScrW() ~= panelW or ScrH() ~= panelH then -- another resolution
		panelW, panelH = ScrW(), ScrH()
		panel:SetSize(panelW, panelH)
	end
	local busy = gui.IsGameUIVisible() -- GMod's menu or console is in front
	if busy then held, new, x, y, repX, repY = 0, 0, 0, 0, { wait = true }, { wait = true } end
	if dev and held ~= 0 then KH2Sora.InputDevice = dev end
	local R = Btn.roles(env.str(env.layout or "kh2sora_layout"))
	if band(new, R.confirm) ~= 0 then ev.confirm = true end
	if band(new, R.cancel) ~= 0 then ev.cancel = true end
	if band(new, B_SQUARE) ~= 0 then ev.reset = true end
	if band(new, B_L1) ~= 0 then ev.prev = true end
	if band(new, B_R1) ~= 0 then ev.next = true end
	if band(new, bor(B_OPT, B_TRI)) ~= 0 then ev.shut = true end
	local all, keys = bor(held, new), not busy and not typing()
	local function dir(plus, minus, stick, kp1, kp2, km1, km2)
		local a = band(all, plus) ~= 0 or stick >= STICK_ON or keys and key(kp1, kp2)
		local b = band(all, minus) ~= 0 or stick <= -STICK_ON or keys and key(km1, km2)
		return (a and 1 or 0) - (b and 1 or 0)
	end
	local dt = FrameTime()
	local dy = Page.held(repY, dir(B_DOWN, B_UP, -y, KEY_DOWN, KEY_S, KEY_UP, KEY_W), dt)
	local raw = dir(B_RIGHT, B_LEFT, math.abs(y) >= STICK_ON and 0 or x, KEY_RIGHT, KEY_D, KEY_LEFT, KEY_A)
	local dx = Page.held(repX, raw, dt)
	ev.down, ev.up, ev.right, ev.left = dy > 0, dy < 0, dx > 0, dx < 0
	ui.heldFor = raw ~= 0 and (ui.heldFor or 0) + dt or 0
	ev.n = ui.heldFor > 1.5 and 10 or 1 -- held long: ten at once
	ev.now = RealTime()
	ev.hold = band(all, R.confirm) ~= 0 or key(KEY_ENTER, KEY_PAD_ENTER, KEY_SPACE)

	refresh()
	local e, st = ev, ui.st
	ev = {}
	if ui.drag then -- the mouse holds a slider: the cursor stays on it
		e.up, e.down, e.left, e.right, e.wheel, e.prev, e.next, e.cat, e.confirm, e.reset = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
	end
	local query = st.query
	if e.confirm or e.cat or e.prev or e.next or e.cancel then flush() end
	local out = M.route(st, ui.rows, env, e)
	if query ~= st.query and IsValid(entry) then entry:SetText(st.query) end
	if out.reset then KH2Sora.Log("SETTINGS reset %s %d", M.CATS[st.cat].key, #out.run) end
	if out.set then pend(out.set[1], out.set[2], out.later) end
	play(out.sound)
	if out.note then KH2Sora.SetMenuNote(out.note, "enemy") end
	if out.close then close(e.shut and band(new, bor(B_OPT, B_TRI)) == 0 and "key" or new ~= 0 and "pad" or "key") end
	if out.run then run(out.run) end -- after closing: the ability screen and the items open over a free screen
	if panel then pending() end
end

-- Esc: GMod asks before it shows its menu (GM:OnPauseMenuShow, false = do not); here it is "back"
hook.Add("OnPauseMenuShow", "kh2sora_setmenu", function()
	if not panel then return end
	if typing() then stopTyping() else ev.cancel = true end
	return false
end)

-- ---------------------------------------------------------------- drawing. Everything in px of a 1920 x 1080 screen, scaled; the bands run to the edges
local S, OX, OY, KIT = 1, 0, 0, "plain"
local function X(x) return OX + x * S end
local function Y(y) return OY + y * S end
local function hot(x, y, w, h, t)
	t.x0, t.y0, t.x1, t.y1 = X(x), Y(y), X(x + w), Y(y + h)
	ui.hot[#ui.hot + 1] = t
	return t
end

local function rect(x, y, w, h, c)
	surface.SetDrawColor(c[1], c[2], c[3], c[4] or 255)
	surface.DrawRect(X(x), Y(y), w * S, h * S)
end
local function band_(y, h, c) -- from edge to edge
	surface.SetDrawColor(c[1], c[2], c[3], c[4] or 255)
	surface.DrawRect(0, math.floor(Y(y)), ScrW(), math.ceil(h * S))
end

-- round shapes as one polygon, made once per size
local shapes = {}
local function shape(w, h, r, point)
	local k = w .. "|" .. h .. "|" .. r .. (point and "p" or "")
	local p = shapes[k]
	if p then return p end
	p = {}
	local function arc(cx, cy, a0)
		for i = 0, 8 do
			local a = math.rad(a0 + i * 11.25)
			p[#p + 1] = { cx + math.cos(a) * r, cy + math.sin(a) * r }
		end
	end
	arc(r, r, 180)
	if point then
		p[#p + 1] = { w - h / 2, 0 }; p[#p + 1] = { w, h / 2 }; p[#p + 1] = { w - h / 2, h }
	else
		arc(w - r, r, 270)
		arc(w - r, h - r, 0)
	end
	arc(r, h - r, 90)
	shapes[k] = p
	return p
end
local verts = {}
local function round(x, y, w, h, r, c, point)
	local p = shape(w, h, r, point)
	for i = 1, #p do
		local v = verts[i] or {}
		verts[i] = v
		v.x, v.y = X(x + p[i][1]), Y(y + p[i][2])
	end
	for i = #p + 1, #verts do verts[i] = nil end
	draw.NoTexture()
	surface.SetDrawColor(c[1], c[2], c[3], c[4] or 255)
	surface.DrawPoly(verts)
end
local function pill(x, y, w, h, c, point) round(x, y, w, h, math.min(w, h) / 2, c, point) end

-- pieces of KH2's camp sheet, in PS2 px (DATA camp.2ld, read off the PC's and the disc's own sheet: the two differ)
local ART = {
	pc = { menu = { 5.5, 69.5, 80.5, 85.5 }, glove = { 109.5, 112.5, 143, 136.5 }, up = { 71, 130.5, 86, 151.5 }, down = { 71, 153, 86, 174.5 }, thumb = { 89.5, 152, 103.25, 174.5 } },
	ps2 = { menu = { 117.5, 241, 190, 256 }, glove = { 69.5, 191.5, 103, 215.5 }, up = { 71, 129.5, 86, 151 }, down = { 71, 153, 86, 173.5 }, thumb = { 89.5, 152, 103.25, 174.5 } },
	frame = { 4, 217.5, 37, 252 }, plate = { 80, 217.5, 113, 252 },
	mickey = { 106, 140.5, 152, 217 }, -- the right half; from inside its edge, so the two halves meet without a line (decided, 2026-12-19)
}
local tint = { 1, 1, 1, 1 }
local function sprite(a, x, y, w, h, r, g, b, al, mirror)
	local Hud = KH2Sora.Hud
	local u0, u1 = a[1], a[3]
	if mirror then u0, u1 = u1, u0 end
	tint[1], tint[2], tint[3], tint[4] = r, g, b, al or 1
	KH2Sora.HudDraw.lit(Hud.mats.camp, Hud.data.sheets.camp, HudClip.rect(0, 0, w, h, u0, a[2], u1, a[4]), X(x), Y(y), S, tint, 0)
end
local function art(name)
	local s = KH2Sora.Hud.data.sheets.camp
	return ART[name] or ((s.scale or 1) > 1 and ART.pc or ART.ps2)[name]
end
local function nine(a, x, y, w, h, o, r, g, b) -- KH2's bevelled frame: its corners stay, its sides stretch
	local e, u, v = 11, { a[1], a[1] + 11, a[3] - 11, a[3] }, { a[2], a[2] + 11, a[4] - 11, a[4] }
	local px, py = { x, x + o, x + w - o, x + w }, { y, y + o, y + h - o, y + h }
	assert(e * 2 < a[3] - a[1])
	for i = 1, 3 do
		for k = 1, 3 do
			if i ~= 2 or k ~= 2 then sprite({ u[i], v[k], u[i + 1], v[k + 1] }, px[i], py[k], px[i + 1] - px[i], py[k + 1] - py[k], r, g, b) end
		end
	end
end
local function frame(x, y, w, h, fill)
	if KIT == "kh2" then
		round(x + 6, y + 6, w - 20, h - 20, 22, fill)
		nine(ART.frame, x, y, w, h, 34, 0.75, 0.75, 0.75)
	else
		round(x, y, w - 8, h - 8, 18, { 127, 176, 255 })
		round(x + 2, y + 2, w - 12, h - 12, 16, { 10, 18, 48 })
		round(x + 2, y + 2, w - 12, h - 12, 16, fill)
	end
end

-- where the page of this frame stands and how it looks -> px of one unit
local function begin(w, h)
	KIT = look()
	S = math.min(w / 1920, h / 1080)
	OX, OY = (w - 1920 * S) / 2, (h - 1080 * S) / 2
	return S
end

-- letters: KH2's own (the camp page's) or a font of this PC
local fonts = {}
local function font(px)
	px = math.max(8, math.floor(px))
	if not fonts[px] then
		fonts[px] = "kh2sora_set" .. px
		surface.CreateFont(fonts[px], { font = "Tahoma", size = px, weight = 500, antialias = true })
	end
	return fonts[px]
end
local laid, laidN = {}, 0
local function layout(t)
	local l = laid[t]
	if l then return l end
	if laidN > 400 then laid, laidN = {}, 0 end
	local f = KH2Sora.Hud.data.font
	l = { w = 0, polys = {}, holes = {} }
	local got = KH2Text.layout(f, t)
	l.w = got.w
	for _, g in ipairs(got.glyphs) do
		if g.missing then
			l.holes[#l.holes + 1] = g -- KH2's letters lack it
		else
			local cw, ch = f.cell[1], f.cell[2]
			local u, v = (g.cell % f.cols) * cw, math.floor(g.cell / f.cols) * ch
			l.polys[#l.polys + 1] = HudClip.rect(g.x * 0.9, 0, (g.x + cw) * 0.9, ch, u, v, u + cw, v + ch)
		end
	end
	laid[t], laidN = l, laidN + 1
	return l
end
local ink = { 1, 1, 1, 1 }
local function width(t, sc)
	if KIT == "kh2" then return layout(t).w * 0.9 * 2 * sc end
	surface.SetFont(font(44 * sc * S))
	return surface.GetTextSize(t) / S
end
local dark4 = { 0, 0, 0, 1 }
local function shadow(x, y, unit, l)
	dark4[4] = 0.75 * ink[4]
	for i = 1, #l.polys do KH2Sora.HudDraw.poly(KH2Sora.Hud.mats.font, KH2Sora.Hud.data.sheets.font, l.polys[i], x, y, unit, dark4, 0) end
end
local function letters(x, y, unit, l)
	local lit, mat, sheet, more = KH2Sora.HudDraw.lit, KH2Sora.Hud.mats.font, KH2Sora.Hud.data.sheets.font, false
	for i = 1, #l.polys do more = lit(mat, sheet, l.polys[i], x, y, unit, ink, 0, nil, 1) or more end
	if more then for i = 1, #l.polys do lit(mat, sheet, l.polys[i], x, y, unit, ink, 0, nil, 2) end end
end
-- sc = KH2 letters of 48 px x sc; c = 0 .. 255; -> the end x
local function say(x, y, t, c, sc, align, a)
	sc, a = sc or 0.7, a or 1
	local w = width(t, sc)
	if align == "right" then x = x - w elseif align == "mid" then x = x - w / 2 end
	if KIT == "kh2" then
		local HD = KH2Sora.HudDraw
		local l, unit = layout(t), 2 * sc * S
		ink[1], ink[2], ink[3], ink[4] = c[1] / 128, c[2] / 128, c[3] / 128, a -- the letters' own pixels are half grey
		if #l.polys > 0 then
			local b = math.floor(a * 20 + 0.5) -- kept as meshes per text, colour and strength
			HD.keep(l, "shadow", b, X(x) + 2 * S, Y(y) + 2 * S, unit, shadow)
			HD.keep(l, "ink", ((c[1] * 256 + c[2]) * 256 + c[3]) * 32 + b, X(x), Y(y), unit, letters)
		end
		for _, g in ipairs(l.holes) do draw.SimpleText(g.text or "?", font(34 * sc * S), X(x) + g.x * 0.9 * unit, Y(y) + 5 * S, Color(c[1], c[2], c[3], 255 * a)) end
	else
		local f = font(44 * sc * S)
		draw.SimpleText(t, f, X(x) + 2 * S, Y(y) + 2 * S, Color(0, 0, 0, 170 * a))
		draw.SimpleText(t, f, X(x), Y(y), Color(c[1], c[2], c[3], 255 * a))
	end
	return x + w
end
local function fit(t, sc, w) -- cut with dots to w
	if width(t, sc) <= w then return t end
	while #t > 1 and width(t .. "...", sc) > w do t = string.sub(t, 1, -2) end
	return t .. "..."
end
local wrapped = {}
local function wrap(t, sc, w, max)
	local k = KIT .. sc .. "|" .. math.floor(S * 1000) .. t
	if wrapped[k] then return wrapped[k] end
	local out, l = {}, ""
	for word in t:gmatch("%S+") do
		local n = l == "" and word or l .. " " .. word
		if l ~= "" and width(n, sc) > w then
			out[#out + 1], l = l, word
		else
			l = n
		end
	end
	out[#out + 1] = l
	while #out > max do out[#out] = nil end
	wrapped[k] = out
	return out
end

local WHITE, YELLOW, DIM, BLUE, GOLD = { 230, 230, 230 }, { 255, 255, 0 }, { 130, 130, 130 }, { 120, 190, 255 }, { 255, 215, 90 }
-- (GMod blends in linear light: 10 % of a bright world is a lot of light)
local INSIDE = { 0, 8, 24, 251 }
local C_TEAL, C_GOLD, C_ON = { 0, 44, 84, 225 }, { 112, 80, 0, 225 }, { 0, 96, 40, 240 }
local function dimmed(c, a) return { c[1], c[2], c[3], (c[4] or 255) * a } end

local function control(r, y, a)
	local v = M.value(ui.st, r, env)
	if r.kind == "check" then
		local on = v == 1
		pill(1604, y + 6, 118, 42, dimmed(on and { 0, 130, 60 } or { 64, 64, 72 }, a))
		say(1663, y + 10, on and "On" or "Off", on and { 255, 255, 255 } or { 170, 170, 170 }, 0.64, "mid", a)
	elseif r.kind == "slider" then
		local f = M.frac(r, v)
		pill(1330, y + 20, 280, 14, dimmed({ 20, 24, 60 }, a))
		if f > 0.06 then pill(1330, y + 20, 280 * f, 14, dimmed({ 255, 190, 0 }, a)) end
		pill(1318 + 280 * f, y + 14, 26, 26, dimmed({ 255, 235, 150 }, a))
		say(1722, y + 9, M.shown(r, v), { 255, 255, 255 }, 0.7, "right", a)
	elseif r.kind == "list" then
		pill(1250, y + 5, 472, 44, dimmed({ 0, 0, 110 }, a))
		say(1274, y + 10, fit(M.entry(r, v, env), 0.64, 396), { 255, 255, 255 }, 0.64, nil, a)
		draw.NoTexture()
		surface.SetDrawColor(255, 215, 90, 255 * a)
		surface.DrawPoly({ { x = X(1684), y = Y(y + 21) }, { x = X(1706), y = Y(y + 21) }, { x = X(1695), y = Y(y + 34) } })
	else
		pill(1250, y + 5, 472, 44, dimmed({ 112, 80, 0 }, a))
		local n = M.count(ui.st, r, env)
		say(1486, y + 10, M.say(r.button, env, n), { 255, 240, 170 }, 0.64, "mid", a)
		if n then -- an arrow on each side, dark where it does not go on
			draw.NoTexture()
			surface.SetDrawColor(255, 215, 90, (n > 1 and 255 or 70) * a)
			surface.DrawPoly({ { x = X(1274), y = Y(y + 27) }, { x = X(1292), y = Y(y + 15) }, { x = X(1292), y = Y(y + 39) } })
			surface.SetDrawColor(255, 215, 90, (n < r.most(env) and 255 or 70) * a)
			surface.DrawPoly({ { x = X(1698), y = Y(y + 27) }, { x = X(1680), y = Y(y + 39) }, { x = X(1680), y = Y(y + 15) } })
		end
	end
end

local function drawList()
	local st = ui.st
	local list = M.list(st, ui.rows, env)
	local search, y = M.searching(st), 200
	local banner = not search and M.banner(st.cat, env) or nil
	local height = M.H_PAGE
	if banner then
		pill(606, y, 1140, 50, { 96, 40, 0, 240 })
		say(640, y + 9, banner, { 255, 215, 120 }, 0.66)
		y, height = y + 60, height - 60
	end
	if #list == 0 then say(640, y + 10, M.empty(st, env), WHITE, 0.7) end
	M.follow(st, list)
	local items = M.items(st, list)
	local first, last = M.window(st, items, height)
	for k = first, last do
		local it = items[k]
		if it.head then
			say(620, y + 2, it.head, BLUE, 0.6)
			rect(620, y + 36, 1116, 2, { 60, 90, 200 })
		elseif it.pic then
			local pic = it.pic == "nametag" and KH2Sora.NameTagPreview or it.pic == "board" and KH2Sora.BoardPreview or it.pic == "cmenu" and env.str("kh2sora_feature_hud") == "1" and KH2Sora.CMenuPreview
			if not (pic and pic(472 * S, (it.h - 12) * S, X(1250), Y(y + 2))) then
				say(1486, y + it.h / 2 - 20, "No picture: switched off, or not in your build", { 130, 165, 215 }, 0.52, "mid")
			end
		else
			local r, on = it.row, it.i == st.cur
			local why = M.why(r, env)
			local a = why and 0.5 or 1
			pill(606, y, 1140, 54, on and C_ON or dimmed(C_TEAL, why and 0.7 or 1))
			local e = say(644, y + 9, r.label, on and YELLOW or WHITE, 0.7, nil, a)
			local hint = search and M.cat_label(r.cat) or M.say(r.hint, env)
			if hint ~= "" then say(e + 22, y + 13, hint, { 130, 165, 215 }, 0.56, nil, a) end
			control(r, y, a)
			local h = hot(606, y, 1140, 54, { row = r, i = it.i })
			if r.kind == "slider" then h.bar0, h.bar1 = X(1330), X(1610) end
			if r.most then h.end0, h.less, h.more, h.end1 = X(1240), X(1316), X(1656), X(1732) end
			if on then ui.at = y end
		end
		y = y + it.h
	end
	if #items > last or first > 1 then
		local f = (first - 1) / math.max(1, #items - (last - first + 1))
		if KIT == "kh2" then
			sprite(art("up"), 1762, 206, 48, 67, 1, 1, 1)
			rect(1784, 276, 3, 500, { 160, 160, 160 })
			sprite(art("thumb"), 1764, 280 + 420 * f, 44, 72, 1, 1, 1)
			sprite(art("down"), 1762, 780, 48, 69, 1, 1, 1)
		else
			pill(1780, 210, 14, 630, { 20, 24, 60 })
			pill(1780, 210 + 520 * f, 14, 110, { 127, 176, 255 })
		end
		hot(1750, 196, 70, 80, { ev = "wheel", arg = 1 })
		hot(1750, 770, 70, 80, { ev = "wheel", arg = -1 })
	end
	return list[st.cur]
end

local function drawDrop(r)
	local d = ui.st.drop
	if not d then return end
	local n = math.min(M.DROP, #d.options)
	local h = n * 56 + 36
	local y0 = math.max(190, math.min((ui.at or 200) + 50, 866 - h))
	frame(1080, y0, 690, h, { 0, 30, 12, 254 })
	ui.hot = {} -- only the list now
	for k = 0, n - 1 do
		local i, y = d.first + k, y0 + 14 + k * 56
		local o, on = d.options[i], d.first + k == d.cur
		if on then pill(1104, y, 630, 50, { 0, 110, 46 }) end
		local c = o.grey and DIM or on and YELLOW or WHITE
		local more = o.grey and (type(o.grey) == "string" and o.grey or "not in your build") or o.hint
		more = more and fit(more, 0.52, 450)
		local room = more and 560 - width(more, 0.52) or 560 -- (1136 .. 1716, 20 between the two: a long name gives way to the reason)
		local e = say(1136, y + 8, fit(o[2], 0.66, o.hint and math.min(330, room) or room), c, 0.66)
		if more then say(math.max(e + 20, 1716 - width(more, 0.52)), y + 13, more, { 150, 190, 160 }, 0.52) end
		hot(1104, y, 630, 54, { drop = i })
	end
	if #d.options > n then
		rect(1745, y0 + 20, 3, h - 48, { 120, 160, 130 })
		pill(1741, y0 + 20 + (h - 108) * (d.first - 1) / (#d.options - n), 11, 60, { 200, 230, 205 })
	end
	if KIT == "kh2" then sprite(art("glove"), 1000, y0 + 4 + (d.cur - d.first) * 56, 107, 77, 1, 1, 1) end
	local o = d.options[d.cur]
	return r, o
end

local NAMES = { ps = { "L1 R1", "D-pad", "Circle", "Cross", "Square", "Triangle" }, xbox = { "LB RB", "D-pad", "B", "A", "X", "Y" } }
local function keysShown()
	local test = env.str("kh2sora_test_padname")
	local dev = Glyph.device(KH2Sora.InputDevice, test ~= "" and test or KH2Sora.PadName and KH2Sora.PadName())
	if dev == "kb" then return { { "Q  E", "Page" }, { "Arrows", "Move, change" }, { "Enter", "Choose" }, { "Esc", "Back" } }, "R", "Tab: search" end
	local n = NAMES[dev] or NAMES.ps
	local west = env.str(env.layout or "kh2sora_layout"):lower() == "west"
	return { { n[1], "Page" }, { n[2], "Move, change" }, { west and n[4] or n[3], "Choose" }, { n[6], "Close" } }, n[5], nil
end

-- the page behind everything: the dimmed world, KH2's bands above and below, the word MENU (word = what the plain look says there)
local function backdrop(w, h, word)
	surface.SetDrawColor(0, 0, 10, 215)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(0, 0, 40, 70)
	for y = 0, h, 4 do surface.DrawRect(0, y, w, 1) end

	-- the bands above and below, as KH2's menu
	local dark, line = { 0, 0, 52, 253 }, KIT == "kh2" and { 0, 0, 225 } or { 70, 110, 220 }
	surface.SetDrawColor(dark[1], dark[2], dark[3], dark[4])
	surface.DrawRect(0, 0, w, math.ceil(Y(150)))
	surface.DrawRect(0, math.floor(Y(884)), w, h)
	band_(150, 7, line)
	band_(877, 7, line)
	surface.DrawRect(X(556), Y(884), 7 * S, h)
	pill(96, 26, 400, 66, { 60, 80, 255 })
	pill(100, 30, 392, 58, { 0, 0, 170 })
	if KIT == "kh2" then sprite(art("menu"), 152, 29, 288, 60, 1.17, 1.17, 1.17) else say(296, 33, word, { 255, 255, 255 }, 1.05, "mid") end
end
local RED, NAVY = { 130, 0, 0, 245 }, { 0, 0, 90, 245 }
local function plate(x, wide, t, off) -- KH2's framed name; off = one that is not chosen
	if KIT == "kh2" then
		round(x + 5, 29, wide - 16, 60, 24, off and NAVY or RED)
		nine(ART.frame, x, 24, wide, 78, 30, off and 0.6 or 1.48, 0.7, off and 1.1 or 0.7)
	else
		pill(x, 28, wide - 12, 62, off and NAVY or RED)
	end
	say(x + 34, 42, fit(t, 0.7, wide - 70), off and DIM or WHITE, 0.7)
end
local function glove(x, y) if KIT == "kh2" then sprite(art("glove"), x, y, 107, 77, 1, 1, 1) end end
local function mickey()
	if KIT ~= "kh2" then return end
	sprite(ART.mickey, 1686, 890, 120, 190, 0, 0, 1.17, 0.9)
	sprite(ART.mickey, 1566, 890, 120, 190, 0, 0, 1.17, 0.9, true)
end

function paint(w, h)
	local st = ui.st
	ui.hot, ui.at = {}, nil
	begin(w, h)
	backdrop(w, h, "SETTINGS")
	for i, t in ipairs({ "GMODHearts", M.searching(st) and "Search" or M.CATS[st.cat].label }) do
		local x = 530 + (i - 1) * 350
		plate(x, i == 1 and 330 or 450, t)
	end
	local typed = typing()
	pill(1350, 30, 480, 60, typed and { 255, 215, 90 } or { 70, 100, 255 })
	pill(1353, 33, 474, 54, { 0, 0, 24 })
	local blink = typed and RealTime() % 1 < 0.5 and "|" or ""
	if st.query == "" and not typed then say(1380, 43, "Search all options", { 120, 135, 190 }, 0.68) else say(1380, 43, fit(st.query, 0.68, 410) .. blink, { 255, 255, 255 }, 0.68) end
	if IsValid(entry) then
		entry:SetPos(X(1350), Y(30))
		entry:SetSize(480 * S, 60 * S)
	end

	-- the pages
	frame(84, 176, 470, 690, INSIDE)
	local y = 196
	for i, c in ipairs(M.CATS) do
		if i == 1 or c.host and not M.CATS[i - 1].host then
			if i > 1 then y = y + 8 end
			say(118, y, c.host and "For the host" or "For you", c.host and { 255, 200, 60 } or BLUE, 0.6)
			y = y + 36
		end
		local on, locked = i == st.cat and not M.searching(st), M.banner(i, env) ~= nil
		local col = locked and { 50, 50, 56, 225 } or c.host and C_GOLD or C_TEAL
		if on then col = c.host and { 212, 152, 0, 250 } or { 0, 84, 160, 250 } end
		pill(108, y, 408, 58, col, true)
		say(142, y + 11, fit(c.label, 0.64, 340), on and YELLOW or locked and DIM or WHITE, 0.64)
		hot(108, y, 408, 60, { ev = "cat", arg = i })
		y = y + 70
	end

	frame(574, 176, 1260, 690, INSIDE)
	local r = drawList()
	if r and ui.at and not st.drop then glove(506, ui.at - 8) end

	-- below: the buttons, and the longer words about the option
	mickey()
	local names, resetKey, tip = keysShown()
	for i, n in ipairs(names) do
		say(64, 896 + i * 38 - 38, n[1], GOLD, 0.58)
		say(212, 896 + i * 38 - 38, n[2], { 200, 205, 225 }, 0.58)
	end
	if tip then say(212, 1048, tip, { 130, 140, 180 }, 0.5) end
	hot(50, 1004, 480, 40, { ev = "shut" })
	local help, reset = M.help(st, r, env), M.can_reset(st, env)
	local told = note()
	local lines = wrap(told or help, 0.66, 920, 3)
	for i, t in ipairs(lines) do say(600, 862 + i * 38, t, told and { 255, 170, 90 } or { 225, 225, 225 }, 0.66) end
	local why = r and M.why(r, env)
	if why then
		say(600, 1026, fit(why, 0.6, reset and 600 or 920), { 255, 170, 90 }, 0.6)
	elseif r and r.cat == "music" and KH2Sora.MusicStatus then
		say(600, 1026, fit("KH2 music: " .. KH2Sora.MusicStatus(), 0.6, 600), { 130, 165, 215 }, 0.6)
	end
	if reset then
		pill(1226, 1012, 320, 54, st.armed and { 220, 120, 0 } or { 190, 160, 90 })
		pill(1229, 1015, 314, 48, st.armed and { 130, 50, 0 } or { 70, 48, 0 })
		say(1386, 1022, (st.armed and "Sure? Press again" or "Reset this page") .. "  " .. resetKey, { 255, 230, 130 }, 0.54, "mid")
		hot(1226, 1012, 320, 54, { ev = "reset" })
	end
	if r then drawDrop(r) end
end

-- cl_welcome.lua draws its cards with these, cl_items.lua its page, in the same look
KH2Sora.SetDraw = { backdrop = backdrop, plate = plate, glove = glove, mickey = mickey, inside = INSIDE, begin = begin, x = X, y = Y, look = look, rect = rect, band = band_, round = round, pill = pill, nine = nine, frame = frame, bevel = ART.frame, say = say, fit = fit, wrap = wrap, width = width }
