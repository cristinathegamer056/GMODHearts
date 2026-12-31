-- KH2's items on the client (items plan task 5; rules core/items.lua, server sv_items.lua). kh2sora_feature_items 0 = nothing here runs.
--   KH2Sora.ItemRows() -> rows, why, dim | nil      the command menu's Items page (cl_cmenu.lua); nil = the feature is off; why = the
--     top row is greyed ("empty" = no row | "anti"); dim = nothing usable inside (Items.top)
--   KH2Sora.ItemPick(slot, src) -> ok, why     a page pick: asks the gate first (air, busy ..: error sound, the page stays open,
--     GUESS), then the slot goes as the impulse of the next real command (KH2Sora.TakeItem, cl_input.lua). The server decides.
--   The slot editor: 8 rows, left / right = none + the 7 items. Opens with Create (PS) / View (Xbox), the command kh2sora_items_menu
--     (bind it) or the GMODHearts menu's button. Pad: D-pad, the layout's confirm (= right) and cancel; keyboard: arrows or WASD,
--     Enter / Space, Backspace / Esc; mouse: click = next, right click = previous, wheel = cursor. The world runs on.
--     KH2Sora.ItemsMenuInput(cmd, lp) -> true = the command is the editor's (empty), also until the pad's buttons are let go after it.
--     While it is open the game sees an idle pad (KH2Sora.PadGate, core/padgate.lua: HUD H4's file), so the right stick does not turn the
--     camera; it reads Pad.ReadRaw() itself, and KH2Sora.LiveRaw() once H4 is there. Only one full screen at a time: refused while H4's
--     ability screen is open, and it closes ("ability") when that one opens.
--     Closes by itself: off | notsora | hit | ability. Dead players may use it.
--   The Keyblade tab (user 2026-12-16; with kh2sora_feature_keyblades): L1 / R1, Q / E or a click on its name. The 24 of KH2Sora.KbPickList;
--     confirm or a click holds it at once through kh2sora_menu_keyblade (the GMODHearts page's way: kept for the next game). Items off: this
--     tab only; Keyblades off: the items only. The host's one-for-all (kh2sora_keyblade_lock): greyed, with the reason.
--   File data/kh2sora/items.txt = his loadout (Items.encode), written and sent when the editor closes with a change; sent once when
--     he is Sora with the feature on. No file = nothing sent: the server's default (3 Potions).
--   net kh2sora_itemfx: KH2's item effect and its sound on that player / NPC (cl_fx.lua KH2Sora.FX.item, cl_sound.lua play_effect):
--     system.0 + se000 #100 at the use, system.1..4 + #101..#104 (itemSeWait later) at the heal.
-- Logs: "kh2sora: ITEMS screen open src=pad|cmd", "ITEMS screen close why=%s", "ITEMS screen refused why=%s", "ITEMS file saved %s", "ITEMS sent %s"; with
--   kh2sora_debug_items 1: "ITEM fx ent=%d el=%d drawn=%d", once "ITEM no fx (a build from before the items: run Setup)"
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Items = include("kh2sora/core/items.lua")
local IM = include("kh2sora/core/itemmenu.lua")
local Forms = include("kh2sora/core/forms.lua")
local Btn = include("kh2sora/core/buttons.lua")
local Params = include("kh2sora/core/params.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
local Gate = include("kh2sora/core/padgate.lua")
local PressHold = include("kh2sora/core/presshold.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local TABS = { kb = { "Q", "E" }, xbox = { "LB", "RB" }, ps = { "L1", "R1" } } -- the two tabs' buttons
assert(PressHold and Gate and Items and IM and Forms and Btn and Params and Pack, "kh2sora: a core file of cl_items.lua did not load")

local band = bit.band
local FILE = "kh2sora/items.txt"
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true } -- core/loco.lua HURT (as cl_cmenu.lua)
local P_L1, P_R1 = 0x0010, 0x0020
local P_CREATE, P_UP, P_DOWN, P_LEFT, P_RIGHT = 0x0200, 0x1000, 0x2000, 0x4000, 0x8000 -- cl_pad.lua Pad.BTN (Xbox: View = Create)
local cvDebug = GetConVar("kh2sora_debug_items")

local function ui(name)
	if name and KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end

-- ---------------------------------------------------------------- the command menu's page
local rowCtx, rows = {}, {}
-- while a boss's script holds him his own motions stand still at "idle" (sh_move.lua heldMove): then the floor under him says it (KH2 asks his object: EXE). Xaldin's Jump:
-- FOOTAGE ps_4320 61.7 to 63.6 s, ps_4380 13.7 to 26.7 s: Items is dim from his leaving the floor to his landing (D-BOSS-583)
local FLOOR_UP, FLOOR_DOWN = 8, 12 -- u (ours: a step's unevenness, not yet a leap)
local ask = { start = Vector(0, 0, 0), endpos = Vector(0, 0, 0) }
local function held_air(me)
	if not (me.GetNW2Int and me:GetNW2Int("kh2sora_cap", 0) > 0 and KH2Sora.MapLine) then return false end
	local h = KH2Sora.BossHold and KH2Sora.BossHold(me)
	local p = h and h.at or me:GetPos()
	ask.start:SetUnpacked(p.x, p.y, p.z + FLOOR_UP)
	ask.endpos:SetUnpacked(p.x, p.y, p.z - FLOOR_DOWN)
	return not KH2Sora.MapLine(ask).Hit
end
function KH2Sora.ItemRows()
	local me = LocalPlayer()
	if not KH2Sora.ItemsOn() or not IsValid(me) or not me.GetItemL1 then return nil end
	local st = KH2Sora.ItemSlots(me)
	rowCtx.anti = Forms.name(me.GetKS_form and me:GetKS_form() or 0) == "anti"
	rowCtx.mp_on = KH2Sora.ItemMP(me)
	rowCtx.grounded = KH2Sora.ItemStateOf(me) and not held_air(me)
	local list = Items.rows(st, rowCtx, rows)
	return list, Items.top(st, rowCtx)
end

local pend = nil -- the slot for the next real command

function KH2Sora.ItemPick(slot, src)
	local me = LocalPlayer()
	local st = KH2Sora.ItemSlots(me)
	local grounded, busy = KH2Sora.ItemStateOf(me)
	local form = me.GetKS_form and me:GetKS_form() or 0
	local item, why = Items.gate(st, slot, KH2Sora.ItemCtx(me, grounded, busy, form))
	if not item then return false, why end
	pend = slot
	return true
end

-- another full screen opens (HUD H4's ability screen): a pick that still waits is not for after it
function KH2Sora.ItemPickDrop() pend = nil end

-- the picked slot's press number (Items.impulse_of), once | 0: cl_input.lua's sender puts it into the commands
function KH2Sora.TakeItem()
	local slot = pend
	pend = nil
	return slot and KH2Sora.ItemsOn() and Items.impulse_of(slot) or 0
end

-- ---------------------------------------------------------------- the loadout file
local function load()
	local s = file.Read(FILE, "DATA")
	return s and Items.decode((s:gsub("%s", ""))) or nil
end

local function send(list)
	local s = Items.encode(list)
	net.Start("kh2sora_items")
	net.WriteString(s)
	NetEnd.server()
	KH2Sora.Log("ITEMS sent %s", s)
end

local function save(list)
	file.CreateDir("kh2sora")
	file.Write(FILE, Items.encode(list))
	KH2Sora.Log("ITEMS file saved %s", Items.encode(list))
end

local sent = false
local function sendOnce(me)
	if sent or not KH2Sora.IsSora(me) then return end
	sent = true
	local list = load()
	if list then send(list) end
end

-- ---------------------------------------------------------------- the editor
local ed, panel, eating = nil, nil, false
local lastHeld = 0 -- the buttons down at the last command
local function abilOpen() return KH2Sora.AbilMenuOpen ~= nil and KH2Sora.AbilMenuOpen() end
local padL = {}

function KH2Sora.ItemsMenuOpen() return ed ~= nil end

local function kbOn() return KH2Sora.KbOn ~= nil and KH2Sora.KbOn() and KH2Sora.KbPickList ~= nil end
local function screenOn() return KH2Sora.ItemsOn() or kbOn() end
local function kbLocked()
	local cv = GetConVar("kh2sora_keyblade_lock")
	return cv ~= nil and cv:GetBool()
end

local function close(why)
	if not ed then return end
	local e = ed
	ed, eating = nil, true
	if KH2Sora.PadGate and not abilOpen() then Gate.close(KH2Sora.PadGate, lastHeld) end
	if IsValid(panel) then panel:Remove() end
	panel = nil
	KH2Sora.Log("ITEMS screen close why=%s", why)
	if not e.changed then return end
	save(e.list)
	if KH2Sora.ItemsOn() then
		sent = true
		send(e.list)
	end
end

local function press(ev, why)
	if not ed then return end
	IM.tabs(ed, KH2Sora.ItemsOn(), kbOn())
	local snd, shut, set = IM.route(ed, ev)
	if set then
		snd = kbLocked() and "error" or "decide"
		if not kbLocked() then RunConsoleCommand("kh2sora_menu_keyblade", set) end
	end
	ui(snd)
	if shut then close(why) end
end

local function lost(me)
	if not screenOn() then return "off" end
	if not IsValid(me) or not KH2Sora.IsSora(me) then return "notsora" end
	if abilOpen() then return "ability" end
	if me:Alive() and me.GetMode and HURT[Pack.mode_name(me:GetMode()) or ""] then return "hit" end
	return nil
end

local KEYS = { [KEY_UP] = "up", [KEY_W] = "up", [KEY_DOWN] = "down", [KEY_S] = "down", [KEY_LEFT] = "left", [KEY_A] = "left",
	[KEY_RIGHT] = "right", [KEY_D] = "right", [KEY_ENTER] = "confirm", [KEY_PAD_ENTER] = "confirm", [KEY_SPACE] = "confirm",
	[KEY_BACKSPACE] = "cancel", [KEY_Q] = "l1", [KEY_E] = "r1" }

-- the look: KH2's menu, drawn with the settings screen's pieces (KH2Sora.SetDraw, cl_setmenu.lua: KH2's camp sheet and letters, or its plain look
-- where the build has none); the places are ours. All in 1920 x 1080 units, in the middle of the screen
local ROW_X, ROW_Y, ROW_W, ROW_H, ROW_STEP = 190, 200, 900, 64, 80
local WHITE, YELLOW, GOLD, DIM, SOFT, WARN = { 230, 230, 230 }, { 255, 255, 0 }, { 255, 215, 90 }, { 130, 130, 130 }, { 200, 205, 225 }, { 255, 170, 90 }
local BLUE, C_ROW, C_ON, C_GREY = { 120, 190, 255 }, { 0, 44, 84, 225 }, { 0, 96, 40, 240 }, { 50, 50, 56, 225 }
local PLATES = { items = { 600, 330 }, kb = { 950, 330 } } -- the two names above: x, width

local function rowAt(p) -- the row under the mouse | nil, the tab under it
	local w, h = p:GetSize()
	local x, y = p:CursorPos()
	local s = math.min(w / 1920, h / 1080)
	x, y = (x - (w - 1920 * s) / 2) / s, (y - (h - 1080 * s) / 2) / s
	for tab, t in pairs(PLATES) do
		if y >= 24 and y <= 102 and x >= t[1] and x <= t[1] + t[2] then return nil, tab end
	end
	local i = math.floor((y - ROW_Y) / ROW_STEP) + 1
	return x >= ROW_X and x <= ROW_X + ROW_W and i >= 1 and i <= Items.SLOTS and i or nil
end

local function does(r) -- what an item gives, in words, out of its own row
	local what = r.hp and r.mp and "HP and MP" or r.hp and "HP" or "MP"
	local much = r.value >= 100 and "all your " .. what or r.value .. "% of your " .. what
	return "Gives back " .. much .. "." .. (r.mega and " Your friends get it too." or "")
end

local function row(D, i, on, grey)
	local y = ROW_Y + (i - 1) * ROW_STEP
	D.pill(ROW_X, y, ROW_W, ROW_H, on and C_ON or grey and C_GREY or C_ROW)
	if on then D.glove(ROW_X - 100, y - 3) end
	return y + 13
end

local function paintItems(D)
	for i = 1, Items.SLOTS do
		local r, on = Items.ROWS[ed.list[i]], i == ed.cur
		local y = row(D, i, on, not r)
		D.say(ROW_X + 40, y, tostring(i), BLUE, 0.7)
		D.say(ROW_X + 110, y, r and r.name or "---", on and YELLOW or r and WHITE or DIM, 0.74)
		if on then D.say(ROW_X + ROW_W - 40, y, "<  >", YELLOW, 0.7, "right") end
	end
	local r = Items.ROWS[ed.list[ed.cur]]
	D.say(1210, 206, "Slot " .. ed.cur, BLUE, 0.6)
	D.say(1210, 250, r and r.name or "Empty", GOLD, 0.95)
	for i, t in ipairs(D.wrap(r and does(r) or "Nothing is in this slot.", 0.7, 570, 4)) do D.say(1210, 290 + i * 44, t, WHITE, 0.7) end
	return "Your slots are filled like this from your next respawn."
end

local function paintKeyblades(D)
	local me = LocalPlayer()
	local held, locked, n = IsValid(me) and KH2Sora.HeldKeyblade(me) or "00", kbLocked(), #ed.kbrows
	for i = 1, Items.SLOTS do
		local r = ed.kbrows[ed.top + i - 1]
		if r then
			local on, has = ed.top + i - 1 == ed.kb, r.set == held
			local y = row(D, i, on, locked and not has)
			local right = has and D.width("In hand", 0.58) + 60 or 40
			D.say(ROW_X + 40, y, D.fit(r.name, 0.74, ROW_W - 60 - right), on and YELLOW or has and GOLD or locked and DIM or WHITE, 0.74)
			if has then D.say(ROW_X + ROW_W - 40, y + 5, "In hand", GOLD, 0.58, "right") end
		end
	end
	if n > Items.SLOTS then
		local all = Items.SLOTS * ROW_STEP - (ROW_STEP - ROW_H)
		D.pill(1106, ROW_Y, 12, all, { 0, 0, 60 })
		D.pill(1106, ROW_Y + all * (ed.top - 1) / n, 12, all * Items.SLOTS / n, BLUE)
	end
	local r = ed.kbrows[ed.kb]
	if r then
		D.say(1210, 206, ed.kb .. " of " .. n, BLUE, 0.6)
		D.say(1210, 250, D.fit(r.name, 0.95, 580), GOLD, 0.95)
		for i, t in ipairs({ { "Strength", r.str }, { "Magic", r.mag } }) do
			D.say(1210, 290 + i * 54, t[1], WHITE, 0.74)
			D.say(1770, 290 + i * 54, tostring(t[2]), YELLOW, 0.74, "right")
		end
		if r.label ~= "" and not tonumber(r.label) then
			D.rect(1210, 466, 560, 2, { 60, 90, 200 })
			D.say(1210, 486, "Ability", BLUE, 0.6)
			D.say(1210, 526, D.fit(r.label, 0.8, 570), WHITE, 0.8)
		end
	end
	return locked and "The host gives everyone the same Keyblade." or "The Keyblade you choose is in your hand at once.", locked
end

local NAMES = { ps = { "Circle", "Cross" }, xbox = { "B", "A" } }
local function keysShown(kb) -- the lines at the bottom left: a button, what it does
	local dev = Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName())
	local tabs = TABS[dev] or TABS.ps
	if dev == "kb" then
		return { { "Arrows", kb and "Move, page" or "Slot, item" }, { "Enter", kb and "Hold it" or "Next item" }, { "Esc", kb and "Close" or "Save, close" } }, tabs
	end
	local cv, n = GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout"), NAMES[dev] or NAMES.ps
	local yes = Btn.roles(cv and cv:GetString() or nil).confirm == 0x0002 and 1 or 2 -- (0x0002 = the right one of the four)
	return { { "D-pad", kb and "Move, page" or "Slot, item" }, { n[yes], kb and "Hold it" or "Next item" }, { n[3 - yes], kb and "Close" or "Save, close" } }, tabs
end

local function makePanel()
	local p = vgui.Create("EditablePanel")
	p:SetPos(0, 0)
	p:SetSize(ScrW(), ScrH())
	p:MakePopup()
	function p:OnKeyCodePressed(k)
		if not (KH2Sora.PadKey and KH2Sora.PadKey(k)) then KH2Sora.InputDevice = "keyboard" end
		if input.LookupKeyBinding(k) == "kh2sora_items_menu" then return press({ cancel = true }, "key") end
		if KEYS[k] then press({ [KEYS[k]] = true }, "key") end
	end
	function p:OnMousePressed(b)
		if not ed then return end
		local i, tab = rowAt(p)
		if tab and tab ~= ed.tab then return press({ r1 = true }, "key") end
		if not i then return end
		if ed.tab == "kb" then
			if b ~= MOUSE_LEFT or not ed.sets[ed.top + i - 1] then return end
			ed.kb = ed.top + i - 1
			return press({ confirm = true }, "key")
		end
		ed.cur = i
		press({ right = b == MOUSE_LEFT, left = b == MOUSE_RIGHT }, "key")
	end
	function p:OnMouseWheeled(d) press({ up = d > 0, down = d < 0 }, "key") end
	function p:Paint(w, h)
		local D = KH2Sora.SetDraw
		if not ed or not D then return end
		D.begin(w, h)
		IM.tabs(ed, KH2Sora.ItemsOn(), kbOn())
		local kb = ed.tab == "kb"
		local keys, tabs = keysShown(kb)
		D.backdrop(w, h, "MENU")
		if ed.items and ed.kbs then
			D.say(585, 44, tabs[1], GOLD, 0.62, "right")
			D.plate(PLATES.items[1], PLATES.items[2], "Items", kb)
			D.plate(PLATES.kb[1], PLATES.kb[2], "Keyblades", not kb)
			D.say(1290, 44, tabs[2], GOLD, 0.62)
		else
			D.plate(PLATES.items[1], PLATES.items[2], kb and "Keyblades" or "Items")
		end
		D.frame(84, 176, 1060, 690, D.inside)
		D.frame(1164, 176, 670, 690, D.inside)
		local note, warn = (kb and paintKeyblades or paintItems)(D)
		D.mickey()
		for i, k in ipairs(keys) do
			D.say(64, 860 + i * 44, k[1], GOLD, 0.6)
			D.say(230, 860 + i * 44, k[2], SOFT, 0.6)
		end
		for i, t in ipairs(D.wrap(note, 0.66, 920, 3)) do D.say(600, 862 + i * 38, t, warn and WARN or WHITE, 0.66) end
	end
	return p
end

local function open(src)
	local why = lost(LocalPlayer())
	if why then
		KH2Sora.Log("ITEMS screen refused why=%s", why)
		return false
	end
	pend = nil -- a pick still waiting (a spell picked with it goes first) is not for after the screen
	local kbrows, sets = kbOn() and KH2Sora.KbPickList() or {}, {}
	for i, r in ipairs(kbrows) do sets[i] = r.set end
	ed = IM.new(load() or Items.decode(Items.DEFAULT), sets, kbOn() and KH2Sora.HeldKeyblade(LocalPlayer()) or nil)
	ed.kbrows = kbrows
	IM.tabs(ed, KH2Sora.ItemsOn(), kbOn())
	panel = makePanel()
	padL.last = nil -- what is down right now (the settings screen's button opened this) is no new press
	if KH2Sora.PadGate then Gate.open(KH2Sora.PadGate) end
	if KH2Sora.LiveRaw then KH2Sora.LiveRaw() end -- (what was pressed before this screen)
	ui("submenu")
	KH2Sora.Log("ITEMS screen open src=%s", src)
	return true
end

concommand.Add("kh2sora_items_menu", function()
	if ed then press({ cancel = true }, "cmd") else open("cmd") end
end, nil, "KH2 item slots and Keyblades: open / close the screen (needs kh2sora_feature_items 1 or kh2sora_feature_keyblades 1; bind it to a key)")

-- what is really down, behind the gate
local function rawHeld()
	local LI, nopad = KH2Sora.LiveInput, GetConVar("kh2sora_debug_nopad")
	if LI and engine.TickCount() <= (LI.until_tick or -1) then return LI.buttons or 0 end
	local pad = not (nopad and nopad:GetBool()) and KH2Sora.Pad and (KH2Sora.Pad.ReadRaw or KH2Sora.Pad.Read)() or nil
	return pad and pad.buttons or 0
end

local padEv = {}
function KH2Sora.ItemsMenuInput(cmd, lp)
	local gate = KH2Sora.PadGate
	if gate and gate.latch ~= 0 and not ed and cmd:CommandNumber() ~= 0 then Gate.release(gate, rawHeld()) end -- let go: free again
	if not KH2Sora.ItemsOn() then pend = nil end
	if not screenOn() then
		if ed then close("off") end
		padL.last, eating = nil, false
		return false
	end
	local real = cmd:CommandNumber() ~= 0
	if real then
		local live
		if ed and KH2Sora.LiveRaw then
			live, lp = KH2Sora.LiveRaw()
		else
			live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
		end
		local nopad = GetConVar("kh2sora_debug_nopad")
		local pad = not live and not (nopad and nopad:GetBool()) and KH2Sora.Pad
			and ((ed or eating) and KH2Sora.Pad.ReadRaw or KH2Sora.Pad.Read)() or nil
		local held = live and live.buttons or pad and pad.buttons or 0
		lastHeld = held
		local new = IM.fresh(padL, held, lp)
		if gui.IsGameUIVisible() then new = 0 end
		if ed and new ~= 0 then
			local R = Btn.roles(GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout") and GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout"):GetString() or nil)
			local e = padEv
			e.up, e.down, e.left, e.right = band(new, P_UP) ~= 0, band(new, P_DOWN) ~= 0, band(new, P_LEFT) ~= 0, band(new, P_RIGHT) ~= 0
			e.l1, e.r1 = band(new, P_L1) ~= 0, band(new, P_R1) ~= 0
			e.confirm, e.cancel = band(new, R.confirm) ~= 0, band(new, R.cancel) ~= 0 or band(new, P_CREATE) ~= 0
			KH2Sora.InputDevice = live and "live" or "pad"
			press(e, "pad")
		elseif band(new, P_CREATE) ~= 0 and not eating and not vgui.CursorVisible() then
			open("pad")
		elseif eating and held == 0 then
			eating = rawHeld() ~= 0
		end
	end
	if not ed and not eating then return false end
	cmd:ClearMovement()
	cmd:ClearButtons()
	return true
end

hook.Add("Think", "kh2sora_items", function()
	if not screenOn() then
		if ed then close("off") end
		return
	end
	local me = LocalPlayer()
	if not IsValid(me) then return end
	if KH2Sora.ItemsOn() then sendOnce(me) end
	if ed then
		local why = lost(me)
		if why then close(why) end
	end
end)

-- Esc: GMod asks before it shows its menu (false = do not); for the editor it is cancel
hook.Add("OnPauseMenuShow", "kh2sora_items", function()
	if not ed then return end
	press({ cancel = true }, "key")
	return false
end)

-- ---------------------------------------------------------------- KH2's item effect and sound
local noFx = false
net.Receive("kh2sora_itemfx", function()
	local ent, el = net.ReadEntity(), net.ReadUInt(3)
	if not KH2Sora.ItemsOn() or not IsValid(ent) or ent:IsDormant() or el > 4 then return end
	if ent:IsPlayer() and KH2Sora.StandIn and KH2Sora.StandIn(ent) then return end -- no build here: no KH2 effects on him
	local name = "sys" .. el
	local drawn, why
	if KH2Sora.FX and KH2Sora.FX.item then drawn, why = KH2Sora.FX.item(ent, name) end
	if cvDebug and cvDebug:GetBool() then
		KH2Sora.Log("ITEM fx ent=%d el=%d drawn=%d", ent:EntIndex(), el, drawn and 1 or 0)
		if why == "elem" and not noFx then
			noFx = true
			KH2Sora.Log("ITEM no fx (a build from before the items: run Setup)")
		end
	end
	local function sound()
		if IsValid(ent) and KH2Sora.Sound and KH2Sora.Sound.play_effect then KH2Sora.Sound.play_effect(ent:WorldSpaceCenter(), name) end
	end
	if el == 0 then sound() else timer.Simple(Params.itemSeWait.value / 60, sound) end
end)

-- ---------------------------------------------------------------- test tools (kh2sora_dbg_item_as / _items_as, sh_debug.lua): what any client could send
concommand.Add("kh2sora_dbg_items_send", function(_, _, args)
	net.Start("kh2sora_items")
	net.WriteString((string.gsub(args[1] or "", "%.", ",")))
	NetEnd.server()
end)
concommand.Add("kh2sora_dbg_items_file", function(_, _, args) -- the loadout file only, as the editor writes it: a test's own start state
	save(Items.decode((string.gsub(args[1] or "", "%.", ","))))
end)
local spam = 0
local spamSlot = 1
concommand.Add("kh2sora_dbg_item_press", function(_, _, args) -- slot, n commands in a row, past the menu's own checks
	spamSlot, spam = math.Clamp(math.floor(tonumber(args[1] or "") or 1), 1, 25), math.Clamp(math.floor(tonumber(args[2] or "") or 1), 1, 100)
end)
concommand.Add("kh2sora_dbg_item_pick", function(_, _, args) -- slot 1..8 as a menu pick, past the menu's own checks: through cl_input.lua's sender
	local slot = tonumber(args[1] or "")
	if slot and slot >= 1 and slot <= Items.SLOTS and slot % 1 == 0 then pend = slot end
end)
-- n slow frames in a row on this client, each held for ms (what a slow PC draws while an item's effect starts)
local slowN, slowMs = 0, 0
concommand.Add("kh2sora_dbg_slowframes", function(_, _, args)
	slowN, slowMs = math.Clamp(math.floor(tonumber(args[1] or "") or 0), 0, 30), math.Clamp(tonumber(args[2] or "") or 0, 0, 300)
end)
hook.Add("Think", "kh2sora_items_slow", function()
	if slowN <= 0 then return end
	slowN = slowN - 1
	local till = SysTime() + slowMs / 1000
	while SysTime() < till do end
end)
hook.Add("CreateMove", "kh2sora_items_press", function(cmd)
	if spam <= 0 or cmd:CommandNumber() == 0 then return end
	spam = spam - 1
	-- a real slot's number changes its phase bit each time (core/presshold.lua): n presses, not one held
	cmd:SetImpulse(PressHold.impulse(Items.impulse_of(spamSlot), spamSlot <= Items.SLOTS and spam % 2 or 0))
end)
