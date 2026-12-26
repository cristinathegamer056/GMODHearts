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
function KH2Sora.ItemRows()
	local me = LocalPlayer()
	if not KH2Sora.ItemsOn() or not IsValid(me) or not me.GetItemL1 then return nil end
	local st = KH2Sora.ItemSlots(me)
	rowCtx.anti = Forms.name(me.GetKS_form and me:GetKS_form() or 0) == "anti"
	rowCtx.mp_on = KH2Sora.ItemMP(me)
	rowCtx.grounded = KH2Sora.ItemStateOf(me)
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

-- the look is ours (GUESS): KH2's item page is camp-menu art, which comes with HUD H4's page drawing
local BACK, FRAME, ROW, SEL = Color(8, 14, 40, 235), Color(120, 150, 230), Color(30, 42, 92, 220), Color(70, 104, 200, 240)
local TEXT, GREY = Color(235, 240, 255), Color(150, 160, 190)
local fontH = 0
local function fonts(h)
	if h == fontH then return end
	fontH = h
	surface.CreateFont("kh2sora_items", { font = "Verdana", size = math.max(12, math.floor(h / 36)), weight = 700, extended = true })
	surface.CreateFont("kh2sora_items_small", { font = "Verdana", size = math.max(10, math.floor(h / 54)), weight = 500, extended = true })
end

local function geometry(w, h)
	local rh = math.floor(h / 18)
	local pw = math.floor(h * 0.62)
	local ph = rh * (Items.SLOTS + 3)
	return math.floor((w - pw) / 2), math.floor((h - ph) / 2), pw, ph, rh
end

local function rowAt(p)
	local x, y = p:CursorPos()
	local px, py, pw, _, rh = geometry(p:GetSize())
	local i = math.floor((y - py) / rh)
	if x < px or x > px + pw then return nil end
	return i >= 1 and i <= Items.SLOTS and i or nil, i == 0 and (x < px + pw / 2 and "items" or "kb") or nil
end

local HELD = Color(255, 214, 110)
local function paintKeyblades(x, y, pw, rh)
	local me = LocalPlayer()
	local held, locked = IsValid(me) and KH2Sora.HeldKeyblade(me) or "00", kbLocked()
	for i = 1, Items.SLOTS do
		local n = ed.top + i - 1
		local r = ed.kbrows[n]
		if r then
			local ry, has = y + rh * i, r.set == held
			draw.RoundedBox(4, x + rh * 0.4, ry + 2, pw - rh * 0.8, rh - 4, n == ed.kb and SEL or ROW)
			draw.SimpleText(r.name, "kh2sora_items", x + rh * 0.8, ry + rh / 2, has and HELD or locked and GREY or TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(string.format("%sStrength %d   Magic %d", has and "In hand     " or "", r.str, r.mag), "kh2sora_items_small", x + pw - rh * 0.8,
				ry + rh / 2, has and HELD or GREY, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
	local r = ed.kbrows[ed.kb]
	local abil = r and not tonumber(r.label) and r.label ~= "" and "     Ability: " .. r.label or ""
	draw.SimpleText(string.format("%d of %d%s", ed.kb, #ed.kbrows, abil), "kh2sora_items_small", x + pw / 2, y + rh * (Items.SLOTS + 1.5), TEXT,
		TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(locked and "The host gives everyone the same Keyblade." or "Up / Down: Keyblade   Left / Right: page   Confirm: hold it   Cancel: close",
		"kh2sora_items_small", x + pw / 2, y + rh * (Items.SLOTS + 2.3), GREY, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
		if not ed then return end
		fonts(h)
		local x, y, pw, ph, rh = geometry(w, h)
		draw.RoundedBox(8, x - 2, y - 2, pw + 4, ph + 4, FRAME)
		draw.RoundedBox(8, x, y, pw, ph, BACK)
		IM.tabs(ed, KH2Sora.ItemsOn(), kbOn())
		local kb = ed.tab == "kb"
		if ed.items and ed.kbs then
			draw.RoundedBox(4, x + (kb and pw / 2 or rh * 0.4), y + 4, pw / 2 - rh * 0.4, rh - 6, SEL)
			draw.SimpleText("Items", "kh2sora_items", x + pw * 0.27, y + rh * 0.5, kb and GREY or TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("Keyblades", "kh2sora_items", x + pw * 0.73, y + rh * 0.5, kb and TEXT or GREY, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			local keys = TABS[Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName())]
			draw.SimpleText(keys[1], "kh2sora_items_small", x + rh * 0.7, y + rh * 0.5, TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(keys[2], "kh2sora_items_small", x + pw - rh * 0.7, y + rh * 0.5, TEXT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText(kb and "Keyblades" or "Items", "kh2sora_items", x + rh * 0.5, y + rh * 0.5, TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		if kb then return paintKeyblades(x, y, pw, rh) end
		for i = 1, Items.SLOTS do
			local ry, on = y + rh * i, i == ed.cur
			local r = Items.ROWS[ed.list[i]]
			draw.RoundedBox(4, x + rh * 0.4, ry + 2, pw - rh * 0.8, rh - 4, on and SEL or ROW)
			draw.SimpleText(i .. ".", "kh2sora_items", x + rh * 0.8, ry + rh / 2, GREY, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(r and r.name or "---", "kh2sora_items", x + rh * 2, ry + rh / 2, r and TEXT or GREY, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if on then draw.SimpleText("<  >", "kh2sora_items", x + pw - rh * 0.8, ry + rh / 2, TEXT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) end
		end
		draw.SimpleText("Up / Down: slot     Left / Right: item     Cancel: save and close", "kh2sora_items_small", x + pw / 2, y + rh * (Items.SLOTS + 1.5),
			TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Your slots are filled like this from your next respawn", "kh2sora_items_small", x + pw / 2, y + rh * (Items.SLOTS + 2.3), GREY,
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
