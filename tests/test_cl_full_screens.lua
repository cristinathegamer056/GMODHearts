-- The two full screens together: HUD H4's ability screen (cl_abilmenu.lua) and the items' slot editor (cl_items.lua) with the real
-- cl_pad / cl_live. Only one is open at a time, whichever came first; both use the one KH2Sora.PadGate; a button that closes one
-- does nothing in the other or in the game.
local check = require("lib.check")
for i, k in ipairs({ "KEY_LEFT", "KEY_A", "KEY_RIGHT", "KEY_D", "KEY_Q", "KEY_E" }) do _G[k] = 40 + i end
_G.TEXT_ALIGN_LEFT, _G.TEXT_ALIGN_CENTER, _G.TEXT_ALIGN_RIGHT = 0, 1, 2
_G.Color = function(...) return { ... } end
_G.timer = { Simple = function() end }
local tickNo, recv, msg = 1, {}, {}
_G.engine = { TickCount = function() return tickNo end, TickInterval = function() return 0.015 end }
local S = require("lib.abil_stub")("tests/fixtures/hud_fake.lua")
local K, me = KH2Sora, S.me
local itemsOn = true
K.ItemsOn = function() return itemsOn end
net.Receive = function(n, f) recv[n] = f end
net.ReadUInt = function() return table.remove(msg, 1) end
net.ReadBool, net.ReadFloat, net.ReadString, net.ReadEntity = net.ReadUInt, net.ReadUInt, net.ReadUInt, net.ReadUInt
_G.Vector = _G.Vector or function(x, y, z) return { x = x, y = y, z = z } end
for _, f in ipairs({ "cl_live", "cl_items" }) do dofile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua") end

local CREATE, OPTIONS, CROSS, DOWN = 0x200, 0x100, 1, 0x2000 -- jp: Cross cancels
local eaten
local function frame(pad) -- one client frame: Think, then CreateMove as cl_input.lua orders it
	tickNo = tickNo + 1
	if pad then S.pad.buttons = pad end
	S.frame()
	S.hooks["Think/kh2sora_items"]()
	local c = { CommandNumber = function() return 1 end, ClearMovement = function() end, ClearButtons = function() end }
	local lp = K.TakeLivePress()
	eaten = K.AbilMenuOpen() or K.ItemsMenuInput(c, lp)
end
local function tap(b) frame(b); frame(0) end
local function fresh()
	itemsOn, S.cvars.kh2sora_feature_hud, me.alive, me.mode, me.nw = true, 1, true, "idle", "163=1,158=1"
	frame(0); frame(0)
	check.eq(K.AbilMenuOpen() or K.ItemsMenuOpen(), false, "both closed"); check.eq(K.PadGate.on, false); check.eq(K.PadGate.latch, 0)
	S.clear()
end

check.run("the slot editor first: no ability screen over it", function()
	fresh(); tap(CREATE); check.eq(K.ItemsMenuOpen(), true); check.eq(K.PadGate.on, true, "the shared gate")
	tap(OPTIONS); check.eq(K.AbilMenuOpen(), false, "OPTIONS"); check.eq(K.ItemsMenuOpen(), true, "and it stays open")
	S.cmds.kh2sora_abilities(me, nil, { "menu" }); check.eq(K.AbilMenuOpen(), false, "the Q menu's button"); check.eq(S.seen("ABIL screen refused why=items"), true)
	check.eq(K.PadGate.on, true, "a refusal leaves the gate alone")
	frame(CROSS); check.eq(K.ItemsMenuOpen(), false, "closed"); check.eq(K.Pad.Read().buttons, 0, "the closing button is not the game's"); check.eq(eaten, true)
	frame(CROSS); check.eq(K.Pad.Read().buttons, 0, "still held"); frame(0); frame(CROSS); check.eq(K.Pad.Read().buttons, CROSS, "the next press is")
end)
check.run("the ability screen first: no slot editor over it", function()
	fresh(); tap(OPTIONS); check.eq(K.AbilMenuOpen(), true); tap(CREATE); check.eq(K.ItemsMenuOpen(), false, "Create / View")
	S.cmds.kh2sora_items_menu(me, nil, {}); check.eq(K.ItemsMenuOpen(), false); check.eq(S.seen("ITEMS screen refused why=ability"), true)
	check.eq(K.AbilMenuOpen(), true, "stays open"); check.eq(K.PadGate.on, true)
	tap(CROSS); check.eq(K.AbilMenuOpen(), false); check.eq(K.PadGate.on, false)
end)
check.run("a waiting item pick is not for after the ability screen", function() -- it waits behind a spell picked in the same command
	fresh()
	local slots, ctx, st = K.ItemSlots, K.ItemCtx, K.ItemStateOf
	K.ItemSlots = function() return require("kh2sora.core.items").fill({ 1, 0, 0, 0, 0, 0, 0, 0 }, 1) end
	K.ItemStateOf = function() return true, false end
	K.ItemCtx = function() return { on = true, alive = true, grounded = true, busy = false, mp_on = false } end
	check.eq(K.ItemPick(1, "pad"), true); check.eq(K.TakeItem(), 231, "used at once without a screen")
	check.eq(K.ItemPick(1, "pad"), true); me.mode = "blow"; tap(OPTIONS); check.eq(K.AbilMenuOpen(), false, "refused")
	check.eq(K.TakeItem(), 231, "a refusal keeps the pick"); me.mode = "idle"
	check.eq(K.ItemPick(1, "pad"), true); tap(OPTIONS); check.eq(K.AbilMenuOpen(), true); tap(CROSS); check.eq(K.AbilMenuOpen(), false)
	check.eq(K.TakeItem(), 0, "dropped when the ability screen opened")
	K.ItemSlots, K.ItemCtx, K.ItemStateOf = slots, ctx, st
end)
check.run("a button held while one closes does not open the other", function()
	fresh(); tap(OPTIONS); frame(CREATE); frame(CREATE + CROSS); check.eq(K.AbilMenuOpen(), false, "Cross closed it")
	frame(CREATE); frame(CREATE); check.eq(K.ItemsMenuOpen(), false, "Create was held before"); frame(0)
	tap(CREATE); check.eq(K.ItemsMenuOpen(), true, "a new press opens"); frame(OPTIONS); frame(OPTIONS + CROSS); check.eq(K.ItemsMenuOpen(), false)
	frame(OPTIONS); frame(OPTIONS); check.eq(K.AbilMenuOpen(), false, "OPTIONS was held before"); frame(0); tap(OPTIONS); check.eq(K.AbilMenuOpen(), true); tap(OPTIONS)
end)
check.run("closing one leaves the other free to open, over and over", function()
	fresh()
	for _ = 1, 3 do
		tap(CREATE); check.eq(K.ItemsMenuOpen(), true); tap(CROSS); check.eq(K.ItemsMenuOpen(), false)
		tap(OPTIONS); check.eq(K.AbilMenuOpen(), true); tap(CROSS); check.eq(K.AbilMenuOpen(), false)
	end
end)
check.run("live presses (tests without a pad) reach the open editor, not the ability screen's reader", function()
	fresh(); tap(CREATE)
	local L = {}
	local function live(b) msg = { 1, true, false, 0, 0, b, b }; recv.kh2sora_live() end
	local IM = require("kh2sora.core.itemmenu")
	local r0 = IM.route
	IM.route = function(st, e) if e.down then L[#L + 1] = 1 end return r0(st, e) end
	live(DOWN); K.LiveInput.buttons = 0; frame(); check.eq(#L, 1, "a press shorter than a frame"); IM.route = r0
	K.LiveInput.until_tick = -1; tap(CROSS); check.eq(K.ItemsMenuOpen(), false)
end)
check.run("with one feature off the other keeps the gate's rule", function()
	fresh(); S.cvars.kh2sora_feature_hud = 0; tap(CREATE); check.eq(K.ItemsMenuOpen(), true); frame(CROSS); check.eq(K.ItemsMenuOpen(), false)
	S.frame(); check.eq(K.PadGate.latch, CROSS, "KH2's HUD off does not let the held button go"); frame(0); check.eq(K.PadGate.latch, 0)
	fresh(); itemsOn = false; tap(CREATE); check.eq(K.ItemsMenuOpen(), false); tap(OPTIONS); check.eq(K.AbilMenuOpen(), true); frame(CROSS)
	check.eq(K.Pad.Read().buttons, 0); frame(0); check.eq(K.PadGate.latch, 0)
end)
