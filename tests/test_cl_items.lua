-- cl_items.lua (items plan task 5) under small GMod stubs: the page's rows, a pick's way into the command, the slot editor on
-- pad / keyboard / live, the loadout file, the effect message. Then cl_cmenu's Items page through cl_input.
local check = require("lib.check")
local Items = require("kh2sora.core.items")
local Params = require("kh2sora.core.params")
local B = require("kh2sora.core.buttons")
for i, k in ipairs({ "UP", "W", "DOWN", "S", "LEFT", "A", "RIGHT", "D", "ENTER", "PAD_ENTER", "SPACE", "BACKSPACE", "Q", "E" }) do _G["KEY_" .. k] = i end
_G.MOUSE_LEFT, _G.MOUSE_RIGHT = 107, 108
_G.TEXT_ALIGN_LEFT, _G.TEXT_ALIGN_CENTER, _G.TEXT_ALIGN_RIGHT = 0, 1, 2

local cv = { kh2sora_feature_items = 1, kh2sora_debug_items = 1, kh2sora_layout = "jp", kh2sora_debug_nopad = 0 }
_G.GetConVar = function(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetInt = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return tostring(cv[n] or "") end }
end
local hooks, cmds, logs, sounds, sent, recv, files, timers = {}, {}, {}, {}, {}, {}, {}, {}
_G.CLIENT, _G.SERVER = true, nil
_G.hook = { Add = function(ev, n, f) hooks[ev .. "/" .. n] = f end }
_G.concommand = { Add = function(n, f) cmds[n] = f end }
_G.IsValid = function(e) return e ~= nil and e ~= false and e.gone ~= true end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.Color = function(...) return { ... } end
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.gui = { IsGameUIVisible = function() return false end }
_G.input = { LookupKeyBinding = function(k) return k == 99 and "kh2sora_items_menu" or nil end }
local drawn = {}
_G.timer = { Simple = function(t, f) timers[#timers + 1] = { t, f } end }
_G.file = { Read = function(n) return files[n] end, Write = function(n, s) files[n] = s end, CreateDir = function() end }
local cur
_G.net = require("lib.netend_stub")({ Start = function(n) cur = { n } end, WriteString = function(s) cur[2] = s end, SendToServer = function() sent[#sent + 1] = cur end,
	Receive = function(n, f) recv[n] = f end, ReadEntity = function() return cur[1] end, ReadUInt = function() return cur[2] end })
local panel
_G.vgui = { CursorVisible = function() return panel ~= nil end, Create = function()
	panel = { SetPos = function() end, SetSize = function() end, MakePopup = function() end, GetSize = function() return 1920, 1080 end,
		CursorPos = function(p) return p.mx or 0, p.my or 0 end, Remove = function(p) p.gone = true panel = nil end }
	return panel
end }
local me = { mode = "idle", alive = true, sora = true, form = 0, hp = 50 }
for k, f in pairs({ Alive = function(s) return s.alive end, GetMode = function(s) return s.mode end, GetKS_form = function(s) return s.form end,
	GetItemL1 = function() return false end, EntIndex = function() return 1 end, IsDormant = function(s) return s.dorm end,
	IsPlayer = function() return true end, WorldSpaceCenter = function() return "c" end }) do me[k] = f end
_G.LocalPlayer = function() return me end
package.loaded["kh2sora.core.loco_pack"] = { mode_name = function(m) return m end }
local st, held, live, fx = Items.fill({ 1, 3, 5, 0, 0, 0, 0, 0 }, 1), 0, nil, {}
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end,
	ItemsOn = function() return cv.kh2sora_feature_items ~= 0 end, ItemSlots = function() return st end, ItemMP = function() return false end,
	ItemStateOf = function() return me.ground ~= false, me.busy or false end,
	ItemCtx = function(p, g, b) return { on = true, alive = p.alive, grounded = g, busy = b, mp_on = false } end,
	Sound = { play_ui = function(n) sounds[#sounds + 1] = n end, play_effect = function(_, n) sounds[#sounds + 1] = n end },
	FX = { item = function(_, n) fx[#fx + 1] = n return true end }, GetLiveInput = function() return live end,
	Pad = { ReadRaw = function() return { buttons = held, rx = 1 } end } }
local Gate = require("kh2sora.core.padgate")
KH2Sora.PadGate = Gate.new()
KH2Sora.Pad.Read = function() return Gate.pad(KH2Sora.PadGate, KH2Sora.Pad.ReadRaw()) end
local function nop() end
KH2Sora.SetDraw = { begin = nop, backdrop = nop, plate = function(_, _, t) drawn[#drawn + 1] = t end, glove = nop, mickey = nop, pill = nop, rect = nop, frame = nop, inside = {},
	say = function(_, _, t) assert(type(t) == "string") drawn[#drawn + 1] = t end, fit = function(t) return t end, wrap = function(t) return { t } end, width = function(t) return #t * 20 end }
_G.Vector = _G.Vector or function(x, y, z) return { x = x, y = y, z = z, SetUnpacked = function(s, a, b, c) s.x, s.y, s.z = a, b, c end } end
dofile("addon/kh2sora/lua/kh2sora/cl_items.lua")
local S, think = KH2Sora, function() hooks["Think/kh2sora_items"]() end

local function cmd(n)
	local c = { imp = 0, clear = false, n = n or 1 }
	c.CommandNumber = function(s) return s.n end
	c.GetImpulse, c.SetImpulse = function(s) return s.imp end, function(s, i) s.imp = i end
	c.ClearMovement, c.ClearButtons = function() end, function(s) s.clear = true end
	return c
end
local function tap(b) -- press and release on the pad
	held = b
	local c = cmd(); local eaten = S.ItemsMenuInput(c, 0)
	held = 0; S.ItemsMenuInput(cmd(), 0)
	return eaten
end
local function seen(s) for _, l in ipairs(logs) do if l:find(s, 1, true) then return true end end return false end
local function fresh()
	logs, sounds, sent, files, timers, fx = {}, {}, {}, {}, {}, {}
	me.mode, me.alive, me.sora, me.form, me.hp, me.ground, me.busy, me.dorm = "idle", true, true, 0, 50, nil, nil, false
	cv.kh2sora_feature_items, held, live = 1, 0, nil
	S.ItemsMenuInput(cmd(), 0)
end

check.run("test_cl_items_rows", function()
	fresh()
	local r, why = S.ItemRows(); check.eq(#r, 3); check.eq(why, nil); check.eq(r[1].label, "Potion"); check.eq(r[2].why, "nomp")
	me.form = 6; r, why = S.ItemRows(); check.eq(why, require("kh2sora.core.forms").name(6) == "anti" and "anti" or nil)
	fresh(); me.ground = false; r, why = S.ItemRows(); check.eq(why, nil, "the page opens in the air"); check.eq(r[1].state, 5)
	check.eq(select(3, S.ItemRows()), true, "state 1"); me.ground = nil; check.eq(select(3, S.ItemRows()), false)
	cv.kh2sora_feature_items = 0; check.eq(S.ItemRows(), nil)
end)
check.run("D-BOSS-583: held by a boss's script in the air (Xaldin's Jump): the row is dim until he is on the floor again", function()
	fresh()
	local z, cap, get = 0, 0, me.GetNW2Int
	me.GetNW2Int = function(s, k, d) if k == "kh2sora_cap" then return cap end return get and get(s, k, d) or d end
	S.BossHold = function() return { at = { x = 5, y = 6, z = z } } end
	S.MapLine = function(a) check.eq(a.start.x, 5) return { Hit = a.start.z >= 0 and a.endpos.z <= 0 } end
	local function dim() return select(3, S.ItemRows()) end
	z = 300; check.eq(dim(), false, "nobody holds him: his own motion says it")
	cap = 252; check.eq(dim(), true); z = 4; check.eq(dim(), false, "a step"); z = 30; check.eq(dim(), true); cap = 0; check.eq(dim(), false)
	me.GetNW2Int, S.BossHold, S.MapLine = get, nil, nil
end)
check.run("test_cl_items_pick", function()
	fresh()
	local ok, why = S.ItemPick(2, "pad"); check.eq(ok, false); check.eq(why, "nomp")
	me.ground = false; check.eq(select(2, S.ItemPick(1, "pad")), "air"); me.ground = nil
	check.eq(S.TakeItem(), 0, "refused = nothing goes out")
	check.eq(S.ItemPick(3, "pad"), true)
	check.eq(S.TakeItem(), 233); check.eq(S.TakeItem(), 0, "once (cl_input.lua's sender repeats it)")
	S.ItemPick(3, "pad"); cv.kh2sora_feature_items = 0; check.eq(S.TakeItem(), 0, "switched off in between"); cv.kh2sora_feature_items = 1; check.eq(S.TakeItem(), 0)
end)
check.run("test_cl_items_pick_dropped_by_the_editor", function() -- it may wait behind a spell picked in the same command
	fresh(); S.ItemPick(1, "pad"); S.ItemPickDrop(); check.eq(S.TakeItem(), 0, "ItemPickDrop: nothing is used later")
	fresh(); check.eq(S.ItemPick(1, "pad"), true)
	tap(0x0200); check.eq(S.ItemsMenuOpen(), true); tap(B.roles("jp").cancel); S.ItemsMenuInput(cmd(), 0)
	check.eq(S.TakeItem(), 0, "not used when the editor closes")
end)
check.run("test_cl_items_editor_pad", function()
	for _, layout in ipairs({ "jp", "west" }) do -- PS and Xbox pads: the same bits by place
		fresh(); cv.kh2sora_layout = layout
		local R = B.roles(layout)
		check.eq(tap(0x0200), true, "Create / View opens, the command is empty"); check.eq(S.ItemsMenuOpen(), true); check.eq(sounds[1], "submenu")
		tap(0x8000); tap(R.confirm); tap(0x2000); tap(0x4000) -- slot 1: Potion -> Ether; slot 2: Potion -> none
		panel:Paint(1920, 1080); check.eq(table.concat(drawn, "|"):find("Ether", 1, true) ~= nil, true); drawn = {}
		check.eq(#sent, 0, "nothing sent while open")
		held = R.cancel; check.eq(S.ItemsMenuInput(cmd(), 0), true); check.eq(S.ItemsMenuOpen(), false)
		check.eq(S.ItemsMenuInput(cmd(), 0), true, "held cancel (= jump) is still the editor's")
		held = 0; S.ItemsMenuInput(cmd(), 0); check.eq(S.ItemsMenuInput(cmd(), 0), false, "let go: free")
		check.eq(files["kh2sora/items.txt"], "3,0,1,0,0,0,0,0"); check.eq(#sent, 1); check.eq(sent[1][2], "3,0,1,0,0,0,0,0")
	end
	cv.kh2sora_layout = "jp"
end)
check.run("test_cl_items_editor_gate", function() -- the camera and all else see an idle pad while it is open
	fresh(); check.eq(S.Pad.Read().rx, 1); tap(0x0200); check.eq(S.ItemsMenuOpen(), true); held = 0x8000
	check.eq(S.Pad.Read().rx, 0, "the right stick does not turn the camera"); check.eq(S.Pad.Read().buttons, 0)
	held = 0; tap(0x8000); held = B.roles("jp").cancel; S.ItemsMenuInput(cmd(), 0); check.eq(S.ItemsMenuOpen(), false)
	check.eq(S.Pad.Read().rx, 1, "the stick is back"); check.eq(S.Pad.Read().buttons, 0, "the closing button is out until let go")
	S.ItemsMenuInput(cmd(), 0); held = 0; S.Pad.Read(); check.eq(S.PadGate.latch ~= 0, true, "only the editor lets it go"); S.ItemsMenuInput(cmd(), 0); check.eq(S.PadGate.latch, 0) held = B.roles("jp").cancel; check.eq(S.Pad.Read().buttons, held)
	fresh(); tap(0x0200); cv.kh2sora_feature_items = 0; held = 0x1; S.ItemsMenuInput(cmd(), 0); check.eq(S.PadGate.on, false, "feature off gives it back")
	held = 0; S.ItemsMenuInput(cmd(), 0); check.eq(S.PadGate.latch, 0)
end)
check.run("test_cl_items_editor_opened_by_a_held_button", function() -- the settings screen's button: Circle / Cross is still down when this opens
	for _, layout in ipairs({ "jp", "west" }) do
		fresh(); cv.kh2sora_layout = layout; held = 0; S.ItemsMenuInput(cmd(), 0)
		held = B.roles(layout).confirm; cmds.kh2sora_items_menu(); check.eq(S.ItemsMenuOpen(), true)
		S.ItemsMenuInput(cmd(), 0); S.ItemsMenuInput(cmd(), 0); held = 0; S.ItemsMenuInput(cmd(), 0)
		tap(B.roles(layout).cancel); check.eq(S.ItemsMenuOpen(), false); check.eq(#sent, 0, "nothing was changed")
	end
	cv.kh2sora_layout = "jp"
end)
check.run("test_cl_items_editor_one_screen", function() -- HUD H4's ability screen
	fresh(); local abil = true; S.AbilMenuOpen = function() return abil end
	tap(0x0200); check.eq(S.ItemsMenuOpen(), false); check.eq(seen("refused why=ability"), true)
	abil = false; tap(0x0200); check.eq(S.ItemsMenuOpen(), true)
	abil = true; Gate.open(S.PadGate); think(); check.eq(S.ItemsMenuOpen(), false, "the ability screen opened: this one goes"); check.eq(S.PadGate.on, true, "the pad is the other screen's")
	abil = false; Gate.close(S.PadGate, 0); S.AbilMenuOpen = nil
end)
check.run("test_cl_items_editor_liveraw", function() -- with H4 the live input is behind the gate too
	fresh(); local raw, presses = nil, 0x8000; S.LiveRaw = function() local p = presses presses = 0 return raw, p end
	S.ItemsMenuInput(cmd(), 0x0200); check.eq(S.ItemsMenuOpen(), true); raw = { buttons = 0 }
	S.ItemsMenuInput(cmd(), 0); presses = 0x8000; S.ItemsMenuInput(cmd(), 0); presses = 0x0001; S.ItemsMenuInput(cmd(), 0)
	check.eq(S.ItemsMenuOpen(), false); check.eq(files["kh2sora/items.txt"], "2,1,1,0,0,0,0,0", "old presses dropped at the opening"); S.LiveRaw = nil
	_G.engine = { TickCount = function() return 5 end }; S.LiveInput = { buttons = 0x1, until_tick = 9 } -- the live button is still down
	fresh(); Gate.close(S.PadGate, 0x1); S.ItemsMenuInput(cmd(), 0); check.eq(S.PadGate.latch, 1, "an idle real pad does not let it go")
	S.LiveInput.buttons = 0; S.ItemsMenuInput(cmd(), 0); check.eq(S.PadGate.latch, 0); S.LiveInput = nil
end)
check.run("test_cl_items_editor_keys", function()
	fresh(); cmds.kh2sora_items_menu(); check.eq(S.ItemsMenuOpen(), true)
	panel:OnKeyCodePressed(KEY_S); panel:OnKeyCodePressed(KEY_RIGHT); panel:OnKeyCodePressed(KEY_BACKSPACE)
	check.eq(files["kh2sora/items.txt"], "1,2,1,0,0,0,0,0")
	fresh(); cmds.kh2sora_items_menu(); check.eq(hooks["OnPauseMenuShow/kh2sora_items"](), false, "Esc"); check.eq(S.ItemsMenuOpen(), false)
	check.eq(#sent, 0, "no change, nothing written"); check.eq(hooks["OnPauseMenuShow/kh2sora_items"](), nil)
	fresh(); cmds.kh2sora_items_menu(); panel.mx, panel.my = 960, 540; panel:OnMousePressed(MOUSE_LEFT); panel:OnMouseWheeled(-1)
	panel:OnKeyCodePressed(99); check.eq(#sent, 1, "mouse, and the bound key closes")
end)
check.run("test_cl_items_editor_live", function()
	fresh(); S.ItemsMenuInput(cmd(), 0x0200); check.eq(S.ItemsMenuOpen(), true); live = { buttons = 0x8000 }
	S.ItemsMenuInput(cmd(), 0x8000); live = { buttons = 0 }; S.ItemsMenuInput(cmd(), 0x0001)
	check.eq(files["kh2sora/items.txt"], "2,1,1,0,0,0,0,0", "one step for a press that is both held and one-shot")
end)
check.run("test_cl_items_editor_closes", function()
	fresh(); tap(0x0200); me.mode = "flinch"; think(); check.eq(S.ItemsMenuOpen(), false); check.eq(seen("close why=hit"), true)
	fresh(); tap(0x0200); me.alive, me.mode = false, "idle"; think(); check.eq(S.ItemsMenuOpen(), true, "a dead player may choose")
	me.sora = false; think(); check.eq(S.ItemsMenuOpen(), false)
	fresh(); me.sora = false; tap(0x0200); check.eq(S.ItemsMenuOpen(), false); check.eq(seen("refused why=notsora"), true)
	fresh(); tap(0x0200); cv.kh2sora_feature_items = 0; check.eq(S.ItemsMenuInput(cmd(), 0), false); check.eq(S.ItemsMenuOpen(), false)
	check.eq(tap(0x0200), false, "feature 0: the button is main's")
end)
check.run("test_cl_items_file_sent_once", function()
	package.loaded["x"] = nil
	fresh(); files["kh2sora/items.txt"] = "2,2,9,0\n"
	dofile("addon/kh2sora/lua/kh2sora/cl_items.lua") -- a new map
	cv.kh2sora_feature_items = 0; hooks["Think/kh2sora_items"](); check.eq(#sent, 0)
	cv.kh2sora_feature_items = 1; me.sora = false; hooks["Think/kh2sora_items"](); check.eq(#sent, 0)
	me.sora = true; hooks["Think/kh2sora_items"](); hooks["Think/kh2sora_items"]()
	check.eq(#sent, 1); check.eq(sent[1][2], "2,2,0,0,0,0,0,0")
end)
check.run("test_cl_items_dbg_file", function() -- items.live's start state: the file only, nothing is sent
	fresh(); files["kh2sora/items.txt"] = "3,1,1,0,0,0,0,0"; cmds.kh2sora_dbg_items_file(nil, nil, { "1.1.1.99" })
	check.eq(files["kh2sora/items.txt"], "1,1,1,0,0,0,0,0"); check.eq(#sent, 0); check.eq(seen("ITEMS file saved 1,1,1,0"), true)
	tap(0x0200); tap(0x8000); tap(B.roles("jp").cancel)
	check.eq(files["kh2sora/items.txt"], "2,1,1,0,0,0,0,0", "the editor starts from it"); fresh()
end)
check.run("test_cl_items_fx", function()
	fresh(); cur = { me, 0 }; recv.kh2sora_itemfx(); check.eq(fx[1], "sys0"); check.eq(sounds[1], "sys0", "at once")
	cur = { me, 2 }; recv.kh2sora_itemfx(); check.eq(fx[2], "sys2"); check.eq(sounds[2], nil); check.near(timers[1][1], Params.itemSeWait.value / 60, 1e-9)
	timers[1][2](); check.eq(sounds[2], "sys2")
	fresh(); me.dorm = true; cur = { me, 1 }; recv.kh2sora_itemfx(); check.eq(#fx, 0, "out of view")
	me.dorm = false; S.StandIn = function() return true end; recv.kh2sora_itemfx(); check.eq(#fx, 0, "the stand-in"); S.StandIn = nil
	cur = { me, 7 }; recv.kh2sora_itemfx(); check.eq(#fx, 0, "unknown element")
	cv.kh2sora_feature_items = 0; cur = { me, 1 }; recv.kh2sora_itemfx(); check.eq(#fx, 0)
end)
check.run("test_cl_items_dbg_pick", function() -- kh2sora_dbg_item_pick: the sender's way, a refused state or not
	fresh(); me.ground = false; local pick = cmds.kh2sora_dbg_item_pick
	pick(nil, nil, { "2" }); check.eq(S.TakeItem(), 232); for _, v in ipairs({ "0", "9", "1.5", "x" }) do pick(nil, nil, { v }); check.eq(S.TakeItem(), 0, v) end
	pick(nil, nil, {}); check.eq(S.TakeItem(), 0); me.ground = nil
end)
check.run("test_cl_items_press_spam", function() -- kh2sora_dbg_item_press: each command is a new press; a slot that is none stays none
	local PH = require("kh2sora.core.presshold")
	math.Clamp = math.Clamp or function(v, a, b) return math.max(a, math.min(b, v)) end
	for slot, want in pairs({ [1] = 5, [8] = 5, [9] = 0, [25] = 0 }) do
		fresh(); cmds.kh2sora_dbg_item_press(nil, nil, { tostring(slot), "5" }); local mem, n, v = 0, 0, nil
		for i = 1, 9 do local c = cmd(i); hooks["CreateMove/kh2sora_items_press"](c); v, mem = PH.press(mem, PH.from_impulse(c.imp)); if require("kh2sora.core.items").slot_of(v) then n = n + 1 end end
		check.eq(n, want, "slot " .. slot)
	end
end)
check.run("test_cl_items_keyblade_tab", function() -- user 2026-12-16: L1 / R1 on the Select screen
	fresh(); drawn = {}
	local ran, kb, hand = {}, true, "00"
	_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
	S.KbOn, S.HeldKeyblade = function() return kb end, function() return hand end
	S.KbPickList = function()
		local t = {}
		for i = 1, 24 do t[i] = { set = string.format("%02d", i - 1), name = "Blade" .. i, str = i, mag = 1, label = i == 2 and "Combo Boost" or "900" } end
		return t
	end
	local function page() drawn = {} panel:Paint(1920, 1080) return table.concat(drawn, "|") end
	tap(0x0200); check.eq(page():find("Keyblades", 1, true) ~= nil and page():find("Potion", 1, true) ~= nil, true, "opens on the items, the other tab named")
	tap(0x0020); local t = page(); check.eq(t:find("Blade1", 1, true) ~= nil and t:find("In hand", 1, true) ~= nil, true); check.eq(t:find("900", 1, true), nil, "an ability without a name is left out")
	tap(0x2000); check.eq(page():find("Ability|Combo Boost", 1, true) ~= nil, true)
	tap(B.roles("jp").confirm); check.eq(table.concat(ran, "|"), "kh2sora_menu_keyblade 01"); check.eq(S.ItemsMenuOpen(), true, "stays open")
	panel.mx, panel.my = 960, 200 + 80 * 3 + 10 -- the 4th row
	panel:OnMousePressed(MOUSE_LEFT); check.eq(ran[2], "kh2sora_menu_keyblade 03"); panel:OnMousePressed(MOUSE_RIGHT); check.eq(#ran, 2)
	cv.kh2sora_keyblade_lock = 1; tap(B.roles("jp").confirm); check.eq(#ran, 2, "the host's one for all"); check.eq(sounds[#sounds], "error")
	check.eq(page():find("The host gives", 1, true) ~= nil, true); cv.kh2sora_keyblade_lock = nil
	panel:OnKeyCodePressed(KEY_Q); check.eq(page():find("Potion", 1, true) ~= nil, true, "Q: back")
	panel.mx, panel.my = 1100, 60; panel:OnMousePressed(MOUSE_LEFT); check.eq(page():find("Strength", 1, true) ~= nil, true, "a click on the other name")
	panel.mx = 700; panel:OnMousePressed(MOUSE_LEFT); check.eq(page():find("Gives back 40% of your HP.", 1, true) ~= nil, true, "and back; what the item does")
	tap(0x0010); tap(0x0200); check.eq(S.ItemsMenuOpen(), false); check.eq(#sent, 0, "no item changed: nothing saved or sent")
	fresh(); cv.kh2sora_feature_items = 0; tap(0x0200); check.eq(S.ItemsMenuOpen(), true, "Items off: the Keyblades alone"); check.eq(page():find("Potion", 1, true), nil)
	kb = false; think(); check.eq(S.ItemsMenuOpen(), false, "both off")
	fresh(); tap(0x0200); tap(0x0020); check.eq(page():find("Keyblades", 1, true), nil, "Keyblades off: as before"); tap(0x0200)
	S.KbOn, S.KbPickList, S.HeldKeyblade = nil, nil, nil
end)
check.run("the tabs name the buttons of what he plays with: keys, PlayStation, Xbox", function()
	fresh() S.KbOn, S.HeldKeyblade = function() return true end, function() return "00" end
	S.KbPickList = function() return { { set = "00", name = "Blade", str = 1, mag = 1, label = "" } } end
	local had, pad = S.InputDevice, S.PadName
	tap(0x0200)
	for _, c in ipairs({ { "keyboard", nil, "Q", "E" }, { "pad", "DualSense", "L1", "R1" }, { "pad", "Xbox Controller", "LB", "RB" }, { "live", "XInput", "LB", "RB" } }) do
		S.InputDevice, S.PadName = c[1], function() return c[2] end
		drawn = {} panel:Paint(1920, 1080)
		local t = "|" .. table.concat(drawn, "|") .. "|"
		check.eq(t:find("|" .. c[3] .. "|", 1, true) ~= nil and t:find("|" .. c[4] .. "|", 1, true) ~= nil, true, c[3] .. ": " .. t)
	end
	tap(0x0200) S.InputDevice, S.PadName, S.KbOn, S.KbPickList, S.HeldKeyblade = had, pad, nil, nil, nil
end)
