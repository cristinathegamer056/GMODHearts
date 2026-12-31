-- cl_input.lua + cl_cmenu's routing cores under small GMod stubs (no game): what KH2's command menu lets into the command
-- (the held-button latches, our notes hud2 review I1 / M2 / M3), and that nothing changes with the menu off (= main).
local check = require("lib.check")
local band, bor, bnot = bit.band, bit.bor, bit.bnot

local B = { IN_ATTACK = 1, IN_JUMP = 2, IN_DUCK = 4, IN_FORWARD = 8, IN_BACK = 16, IN_USE = 32, IN_MOVELEFT = 512,
	IN_MOVERIGHT = 1024, IN_ATTACK2 = 2048, IN_RELOAD = 8192, IN_ALT1 = 16384, IN_SPEED = 131072, IN_WALK = 262144,
	IN_WEAPON1 = 1048576, IN_WEAPON2 = 2097152, IN_BULLRUSH = 4194304 }
for k, v in pairs(B) do _G[k] = v end
_G.MOUSE_MIDDLE = 109
local cvars = { kh2sora_layout = "jp", kh2sora_feature_drive = 1 }
local function cv(n)
	return { GetBool = function() return (tonumber(cvars[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cvars[n]) or 0 end,
		GetInt = function() return tonumber(cvars[n]) or 0 end, GetString = function() return tostring(cvars[n] or "") end }
end
local hooks = {}
_G.CLIENT = true
_G.GetConVar, _G.CreateClientConVar = cv, cv
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.RealTime, _G.CurTime = function() return 0 end, function() return 0 end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.input = { IsMouseDown = function() return false end }
_G.vgui = { CursorVisible = function() return false end }
_G.timer = { Simple = function() end }
_G.concommand = { Add = function() end }
local me = { kb = true, engine = false }
_G.LocalPlayer = function() return me end

local CMenu = require("kh2sora.core.cmenu")
local In = require("kh2sora.core.cmenuinput")
local m, st, on = CMenu.new(), { form = 0, drive_on = true, drive_rows = { { id = "valor" } } }, true
local padButtons, pend = nil, false
_G.KH2Sora = {
	Log = function() end, IsSora = function() return true end, HasKeyblade = function() return me.kb end,
	EngineMoves = function() return me.engine end,
	Pad = { Read = function() return padButtons and { buttons = padButtons, lx = 0, ly = 0, rx = 0, ry = 0, l2 = 0, r2 = 0 } end },
	CMenuActive = function() return on and me.kb end,
	CMenuTakes = function() return on and me.kb and not me.engine end,
	CMenuPress = function(ev)
		st.shortcut = KH2Sora.ShortcutHeld ~= nil and KH2Sora.ShortcutHeld() -- (cl_cmenu.lua state())
		return In.route(m, st, ev)
	end,
	CMenuTakeAttack = function() local p = pend; pend = false; return p end,
}
dofile("addon/kh2sora/lua/kh2sora/cl_input.lua")
local move = hooks["CreateMove/kh2sora_input"]

local num = 0 -- the last real command's number
local function cmd(buttons, n)
	if not n then num = num + 1; n = num end
	local c = { b = buttons, raw = 0 }
	function c:CommandNumber() return n end
	function c:GetImpulse() return self.raw end
	function c:SetImpulse(i) self.raw = i end
	function c:KeyDown(k) return band(self.b, k) ~= 0 end
	function c:RemoveKey(k) self.b = band(self.b, bnot(k)) end
	function c:GetButtons() return self.b end
	function c:SetButtons(b) self.b = b end
	function c:GetMouseX() return 0 end
	for _, f in ipairs({ "SetForwardMove", "SetSideMove", "SetUpMove", "SetViewAngles", "SetMouseX", "SetMouseY" }) do c[f] = function() end end
	return c
end
-- one client frame: a scratch command, then the real one -> IN_ATTACK, IN_JUMP of the real one
local function tick(buttons, pad)
	padButtons = pad
	move(cmd(buttons, 0))
	local c = cmd(buttons)
	move(c)
	return c:KeyDown(IN_ATTACK), c:KeyDown(IN_JUMP)
end
local function fresh()
	on, me.kb, me.engine, pend = true, true, false, false
	m.page, m.cur, m.sub = "top", 1, 1
	num = num + 10 -- (a pause: the last case's press has ended)
	tick(0); tick(0)
end

local CIRCLE, CROSS = 0x2, 0x1

-- 12 presses a second for a second at 66 commands a second -> attack presses the game sees
local function mash(key, pad)
	local n, was = 0, false
	for i = 0, 65 do
		local down = (i * 12 / 66) % 1 < 0.5
		local atk = tick(down and key or 0, pad and (down and pad or 0) or nil)
		if atk and not was then n = n + 1 end
		was = atk
	end
	return n
end
check.run("test_cl_input_mash", function()
	for _, menu in ipairs({ false, true }) do
		fresh(); on = menu
		check.eq(mash(IN_ATTACK), 12, "mouse 1, menu " .. tostring(menu))
		fresh(); on = menu
		check.eq(mash(0, CIRCLE), 12, "pad, menu " .. tostring(menu))
	end
end)
check.run("test_cl_input_rows", function() -- Q4: only the Attack row swings; the press that opened a page never does
	fresh(); m.cur = 4
	check.eq(tick(IN_ATTACK), false, "opens"); check.eq(m.page, "drive", "page"); check.eq(tick(IN_ATTACK), false, "held")
	tick(0)
	local _, jump = tick(IN_JUMP); check.eq(jump, false, "closes, no jump"); check.eq(m.page, "top", "closed")
	_, jump = tick(IN_JUMP); check.eq(jump, false, "held"); tick(0); _, jump = tick(IN_JUMP); check.eq(jump, true, "the next one jumps")
	tick(0); check.eq(tick(IN_ATTACK), true, "on Attack again"); check.eq(tick(IN_ATTACK), true, "held, as main")
end)
check.run("test_cl_input_gun_after_grey", function() -- M3
	for _, pad in ipairs({ false, true }) do
		local key, p = pad and 0 or IN_ATTACK, pad and CIRCLE or nil
		fresh(); m.cur = 2
		check.eq(tick(key, p), false, "Magic: nothing"); me.kb = false
		check.eq(tick(key, p), false, "the gun comes out with it held: no shot"); check.eq(tick(key, p), false, "held on")
		tick(0); if not pad then check.eq(tick(key, p), true, "a new press shoots") end
	end
	fresh(); m.cur = 2; tick(IN_ATTACK); me.engine = true
	check.eq(tick(IN_ATTACK), false, "noclip with it held"); tick(0); check.eq(tick(IN_ATTACK), true, "a new press, as main")
end)
check.run("test_cl_input_pending_attack", function() -- M2: kh2sora_cmenu_confirm's attack does not wait for later
	fresh(); pend = true
	for i = 1, 6 do check.eq(tick(0), true, "held for 6 commands: " .. i) end
	check.eq(tick(0), false, "once")
	fresh(); pend = true; me.engine = true; tick(0); me.engine = false
	check.eq(tick(0), false, "dropped when the menu takes no input")
end)
-- presshold work: a press in one command is lost when the server drops it: 6 commands; the game counts one press (KeyPressed)
check.run("test_cl_input_confirm_hold", function()
	local function presses(n, at) -- at[i] = "c" a confirm, "m" mouse 1 for 3 commands; -> presses the game sees
		fresh()
		local c, was, m = 0, false, 0
		for i = 1, n do
			if at[i] == "c" then pend = true elseif at[i] == "m" then m = 3 end
			local a = tick(m > 0 and IN_ATTACK or 0)
			m = m - 1
			if a and not was then c = c + 1 end
			was = a
		end
		return c
	end
	check.eq(presses(30, { [3] = "c" }), 1)
	for gap = 2, 12 do
		check.eq(presses(40, { [3] = "c", [3 + gap] = "c" }), 2, "two confirms, gap " .. gap)
		check.eq(presses(40, { [3] = "c", [3 + gap] = "m" }), 2, "then mouse 1, gap " .. gap)
	end
	fresh(); pend = true; tick(0); me.engine = true; tick(0); me.engine = false
	check.eq(tick(0), false, "noclip ends it")
	fresh(); pend = true; tick(0); me.kb = false
	check.eq(tick(0), false, "the gun comes out: no shot")
end)
check.run("test_cl_input_menu_off_is_main", function()
	fresh(); on = false
	check.eq(tick(IN_ATTACK), true, "attack"); on = true
	check.eq(tick(IN_ATTACK), true, "held while the menu comes on"); on = false; check.eq(tick(IN_ATTACK), true, "and goes")
	local _, jump = tick(0, CROSS); check.eq(jump, true, "pad jump")
end)

check.run("test_cl_input_abil_screen", function() -- HUD H4: the ability screen is open: an idle command, in both kinds
	local cleared, set = 0, 0
	KH2Sora.AbilMenuOpen = function() return true end
	for _, n in ipairs({ 0, 1 }) do
		local c = cmd(B.IN_ATTACK + B.IN_JUMP + B.IN_FORWARD, n)
		c.ClearMovement = function() cleared = cleared + 1 end
		c.ClearButtons = function(x) x.b = 0 end
		c.SetForwardMove = function() set = set + 1 end
		move(c)
		check.eq(c.b, 0, "no buttons"); check.eq(set, 0, "no stick")
	end
	check.eq(cleared, 2, "stands still")
	KH2Sora.AbilMenuOpen = nil
end)

check.run("test_cl_input_items", function() -- items plan task 5: the open slot editor takes the command; a picked slot goes into it
	local open, pick, dropped = true, 0, 0
	KH2Sora.ItemsMenuInput = function() return open end
	KH2Sora.TakeItem = function() local p = pick; pick = 0; return p end
	KH2Sora.ItemPickDrop = function() pick = 0; dropped = dropped + 1 end
	local function icmd(n) return cmd(B.IN_FORWARD, n) end
	pick = 233; local c = icmd(); move(c); check.eq(c.raw, 0); check.eq(c.b, B.IN_FORWARD, "nothing after the editor touches it"); check.eq(pick, 0, "dropped")
	open = false; pick = 233; c = icmd(0); move(c); check.eq(c.raw, 0); check.eq(pick, 233, "a scratch command takes nothing")
	me.engine = true; c = icmd(); move(c); me.engine = false; check.eq(c.raw, 0, "noclip"); check.eq(pick, 0, "dropped, not kept, in noclip")
	local PH = require("kh2sora.core.presshold")
	pick = 233; c = icmd(); c.raw = 100; move(c); check.eq(c.raw, 100, "the flashlight first")
	local n = 0; for _ = 1, 40 do c = icmd(); move(c); if c.raw ~= 0 then n = n + 1; check.eq((PH.from_impulse(c.raw)), 233) end end
	check.eq(n, PH.HOLD, "then the item, in 12 commands")
	KH2Sora.ItemsMenuInput, KH2Sora.TakeItem, KH2Sora.ItemPickDrop = nil, nil, nil
end)

-- the gestures (sh_gesture.lua): the only way of a chosen one into his command
check.run("test_cl_input_gesture_pick", function()
	local K, PH, Gesture = KH2Sora, require("kh2sora.core.presshold"), require("kh2sora.core.gesture")
	local want, item = 0, 0
	K.TakeGesture = function() local w = want; want = 0; return w end
	K.TakeItem = function() local i = item; item = 0; return i end
	local function sent(n) -- the presses the server counts in n commands
		local o, mem = {}, 0
		for _ = 1, n do
			local c, v = cmd(0); move(c); v, mem = PH.press(mem, PH.from_impulse(c.raw))
			if v ~= 0 then o[#o + 1] = v end
		end
		return table.concat(o, " ")
	end
	for _, kb in ipairs({ true, false }) do -- (with another weapon in his hand too)
		for i = 1, #Gesture.LIST + 1 do
			fresh(); me.kb = kb
			local v = Gesture.press(Gesture.LIST[i] and i or "stop")
			want = v; local s = cmd(0, 0); move(s); check.eq(s.raw, 0); check.eq(want, v, "a scratch command takes nothing")
			check.eq(sent(40), tostring(v), "once")
		end
	end
	fresh(); want, item = Gesture.press(1), 233; check.eq(sent(1), "233", "an item first"); check.eq(want, Gesture.press(1), "it waits"); check.eq(sent(40), tostring(Gesture.press(1)))
	fresh(); want, me.engine = Gesture.press(1), true; check.eq(sent(1), "", "noclip"); me.engine = false; check.eq(want, 0, "dropped, not kept"); check.eq(sent(20), "")
	want = Gesture.press(1); K.ItemsMenuInput = function() return true end; check.eq(sent(1), ""); K.ItemsMenuInput = nil; check.eq(sent(20), "", "nor behind a full screen")
	K.TakeGesture, K.TakeItem = nil, nil
end)
check.run("test_cl_input_gesture_attack", function() -- in a gesture WeaponKind is nil (sh_weapons.lua): the pad's attack still has to end it (GestureLatch reads IN_ATTACK / IN_ATTACK2 / IN_BULLRUSH)
	local K, id, on2, read = KH2Sora, nil, true, KH2Sora.Pad.Read
	K.GestureOf = function(p) check.eq(p, me) return id end
	K.WeaponKind = function() if on2 and not id then return "gun" end end
	K.WeaponsOn = function() return on2 end
	local l2 = 0
	K.Pad.Read = function() local p = read(); if p then p.l2 = l2 end return p end
	local function go(pad) padButtons = pad; local c = cmd(0); move(c); return c end
	fresh(); me.kb = false
	check.eq(go(CIRCLE):KeyDown(IN_ATTACK), true, "the gun shoots, as before"); go(0)
	id = "sit"
	check.eq(go(0).b, 0, "nothing pressed"); check.eq(go(CIRCLE):KeyDown(IN_ATTACK), true, "as the mouse"); go(0)
	l2 = 255; check.eq(go(0):KeyDown(IN_ATTACK2), true, "L2 too"); l2 = 0
	on2 = false -- weapons 0: the pad fires no other weapon; ending the gesture must not either
	local c = go(CIRCLE); check.eq(c:KeyDown(IN_BULLRUSH), true, "weapons 0: ends it"); check.eq(c:KeyDown(IN_ATTACK), false, "and no shot"); go(0)
	id = nil; check.eq(go(CIRCLE).b, 0, "weapons 0, no gesture: nothing, as main"); go(0)
	K.GestureOf, K.WeaponKind, K.WeaponsOn, K.Pad.Read = nil, nil, nil, read
end)

-- ---------------------------------------------------------------- magic task 9: L1 + a face button
local L1, SQUARE, TRI = 0x10, 0x4, 0x8
local casts, taken, l1on, magicOn = {}, 0, nil, false
local S = KH2Sora
local function withMagic(f)
	S.MagicOn = function() return magicOn end
	S.ShortcutL1 = function(h) l1on = h end
	S.MagicCast = function(id, src) casts[#casts + 1] = id .. src; taken = id; return true end
	S.TakeCast = function() local t = taken; taken = 0; return t end
	S.MagicImpulse = function(id) return 240 + id end
	magicOn = true
	fresh(); casts, taken = {}, 0
	f()
	S.MagicOn, S.ShortcutL1, S.MagicCast, S.TakeCast, S.MagicImpulse = nil, nil, nil, nil, nil
end
local PH, pmem = require("kh2sora.core.presshold"), 0
-- one frame with the pad: the real command
local function ptick(pad, engine_keys)
	padButtons = pad
	local s = cmd(engine_keys or 0, 0); move(s)
	check.eq(s.raw, 0, "never on a scratch command")
	local c = cmd(engine_keys or 0); move(c)
	local v
	v, pmem = PH.press(pmem, PH.from_impulse(c.raw))
	c.imp = v ~= 0 and v or nil -- as the server counts it: the first of a press's commands
	return c, s
end
local function bits(c) return c:KeyDown(IN_ATTACK), c:KeyDown(IN_JUMP), c:KeyDown(IN_SPEED) end
local function none(c, what)
	local a, j, r = bits(c)
	check.eq(a or j or r, false, what)
end

check.run("test_cl_input_shortcut", function()
	withMagic(function()
		for _, menu in ipairs({ true, false }) do
			for slot, b in ipairs({ TRI, SQUARE, CROSS, CIRCLE }) do
				fresh(); on = menu; casts = {}
				ptick(L1); check.eq(l1on, true, "the list shows")
				local c, s = ptick(L1 + b)
				check.eq(c.imp, 240 + slot, "slot " .. slot); check.eq(casts[1], slot .. "pad"); none(c, "no jump / roll / attack"); none(s, "scratch too")
				c = ptick(L1 + b); check.eq(c.imp, nil, "one press"); none(c, "held")
				c = ptick(b); none(c, "L1 let go first"); check.eq(m.page .. m.cur, "top1", "the menu saw nothing")
				ptick(0); c = ptick(b)
				check.eq(#casts, 1); check.eq(c.imp, nil)
				if b ~= TRI then
					local a, j, r = bits(c)
					check.eq(a or j or r, true, "its own button again")
				end
			end
		end
	end)
end)

check.run("test_cl_input_shortcut_off", function()
	withMagic(function()
		magicOn = false
		fresh(); on = false
		local c = ptick(L1 + CROSS); check.eq(c.imp, nil); check.eq(c:KeyDown(IN_JUMP), true, "feature 0: a jump, as main"); check.eq(#casts, 0)
		magicOn = true; c = ptick(L1 + CROSS); check.eq(c:KeyDown(IN_JUMP), true, "held while it comes on: goes on"); check.eq(#casts, 0)
		fresh(); me.kb = false; c = ptick(L1 + CIRCLE); check.eq(c.imp, nil, "a gun"); check.eq(#casts, 0)
		fresh(); me.engine = true; ptick(L1 + CROSS); check.eq(#casts, 0, "noclip")
		fresh(); on = false; ptick(CROSS); c = ptick(CROSS + L1); check.eq(c:KeyDown(IN_JUMP), true, "a held jump goes on under L1"); check.eq(#casts, 0)
	end)
end)

check.run("test_cl_input_shortcut_limit", function() -- Limit Form's own shortcuts with magic switched off (D-LIM-23)
	withMagic(function()
		local form = true
		S.LimitShort = function() return form end
		magicOn = false
		for slot, b in ipairs({ TRI, SQUARE, CROSS, CIRCLE }) do
			fresh(); on = false; casts, taken = {}, 0
			ptick(L1); check.eq(l1on, true, "the page")
			local c = ptick(L1 + b); check.eq(casts[1], slot .. "pad"); none(c, "no jump / roll / attack")
			ptick(0)
		end
		form = false; l1on = true; casts = {}
		local c = ptick(L1); check.eq(l1on, false, "out of the form: no page")
		c = ptick(L1 + CROSS); check.eq(c:KeyDown(IN_JUMP), true, "a jump, as before"); check.eq(#casts, 0)
		S.LimitShort = nil
	end)
end)

check.run("test_cl_input_shortcut_duel", function() -- over a duel invite Triangle + L1 is a spell, not the answer
	withMagic(function()
		local sent = 0
		_G.net = { Start = function() sent = sent + 1 end, WriteUInt = function() end, WriteEntity = function() end, SendToServer = function() end }
		S.ReactionSlot = { top = function() return { id = "duel_invite", action = "accept", keys = {} } end }
		ptick(L1); local c = ptick(L1 + TRI); check.eq(c.imp, 241); check.eq(sent, 0)
		ptick(0); c = ptick(TRI); check.eq(sent, 1, "alone it answers"); check.eq(c.imp, nil)
		S.ReactionSlot = nil
	end)
end)

check.run("test_cl_input_menu_pick_casts_in_the_same_command", function()
	withMagic(function()
		local press = S.CMenuPress
		S.CMenuPress = function(ev) if ev.confirm then taken = 5 end return press(ev) end
		local c = ptick(CIRCLE); check.eq(c.imp, 245)
		S.CMenuPress = press
		ptick(0); taken = 5; me.engine = true; ptick(0); check.eq(taken, 0, "not kept through noclip")
	end)
end)

check.run("test_cl_input_shortcut_dpad", function() -- review M-1: under the shortcut page the menu's hidden cursor stays
	withMagic(function()
		local sh = false
		S.ShortcutHeld = function() return sh end
		fresh(); on = true
		sh = true; ptick(L1); ptick(L1 + 0x2000); check.eq(m.cur, 1, "L1 + Down")
		sh = false; ptick(0x2000); check.eq(m.cur, 1, "still held when L1 goes up: no new press")
		local c = ptick(CIRCLE); check.eq(c:KeyDown(IN_ATTACK), true, "Circle attacks"); check.eq(m.page, "top")
		ptick(0); ptick(0x2000); check.eq(m.cur, 2, "alone it moves")
		S.ShortcutHeld = nil
	end)
end)

-- ---------------------------------------------------------------- limit task 10: Triangle / E while a Limit runs
local RC, RC2 = 8388608, 16777216
_G.IN_GRENADE1, _G.IN_GRENADE2 = RC, RC2
local lmode, flashes = "limit", 0
local seenRc = {}
local function withLimit(f)
	seenRc.a, seenRc.b = nil, nil
	S.AnimPick = { mode_name = function(v) return v end }
	S.CMenuRcUsed = function() flashes = flashes + 1 end
	me.GetMode = function() return lmode end
	me.GetKS_form = function() return 3 end
	lmode = "idle"; fresh(); lmode, flashes = "limit", 0
	f()
	S.AnimPick, S.CMenuRcUsed, me.GetMode, me.GetKS_form = nil, nil, nil, nil
end
local function rc(c) -- what the mover counts: a new edge of either button (mv:KeyPressed), over the commands given here
	local a, b = c:KeyDown(RC), c:KeyDown(RC2)
	local e = a and not seenRc.a or b and not seenRc.b
	seenRc.a, seenRc.b = a, b
	return e or false
end

check.run("test_cl_input_react", function()
	withLimit(function()
		for _, menu in ipairs({ true, false }) do
			for _, pad in ipairs({ true, false }) do
				local function t(down) return ptick(pad and (down and TRI or 0) or nil, not pad and down and IN_USE or 0) end
				fresh(); on = menu
				local c, s = t(true)
				check.eq(rc(c), true, "a press"); check.eq(s:KeyDown(RC) or s:KeyDown(RC2), false, "never on a scratch command")
				check.eq(c:KeyDown(IN_USE) or s:KeyDown(IN_USE), false, "no +use"); none(c, "nothing else")
				c = t(true); check.eq(rc(c), false, "one command"); check.eq(c:KeyDown(IN_USE), false, "held")
				t(false); check.eq(rc(t(true)), true, "the next one"); t(false)
			end
		end
	end)
end)

check.run("test_cl_input_full_screens_drop_casts", function() -- the ability screen / the item slot editor over a waiting spell and a held L1
	withMagic(function()
		for _, name in ipairs({ "AbilMenuOpen", "ItemsMenuInput" }) do
			fresh(); ptick(L1); check.eq(l1on, true); taken, casts = 5, {}
			S[name] = function() return true end
			local c = cmd(0); c.ClearMovement, c.ClearButtons = function() end, function() end; 
			padButtons = L1 + CROSS; move(c)
			check.eq(c.raw, 0, name); check.eq(taken, 0, "nothing waits behind it"); check.eq(l1on, false, "no shortcut page")
			S[name] = nil; c = ptick(L1 + CROSS); check.eq(c.imp, nil, "held since then: no press"); check.eq(#casts, 0)
			ptick(0); ptick(L1); c = ptick(L1 + CROSS); check.eq(c.imp, 243, "a new one counts")
		end
	end)
end)

-- the follow-up over a bad line: 12 commands a press, two buttons in turn; each press counts once, as long as one of its commands arrives
check.run("test_cl_input_react_lost_commands", function()
	withLimit(function()
		for lost = 0, 11 do
			fresh(); seenRc = {}; local n = 0
			for i = 1, 30 do -- pressed at 1 and again at 13 (0.18 s later), the first `lost` commands of each never arrive
				local c = ptick((i <= 4 or i >= 13 and i <= 16) and TRI or 0)
				if (i - 1) % 12 >= lost and rc(c) then n = n + 1 end
			end
			check.eq(n, 2, "two presses, " .. lost .. " commands of each lost")
		end
		fresh(); seenRc = {}; local n = 0
		for i = 1, 40 do if rc(ptick(i % 5 < 2 and TRI or 0)) then n = n + 1 end end
		check.eq(n, 9, "13 presses a second: each one counts")
	end)
end)

check.run("Trinity Limit: Break is a press as a Limit's follow-up, in base form, pad and keyboard; the number of the target rows goes with every command; the row's press", function()
	withLimit(function()
		local on9, shown, up = true, true, nil
		me.GetKS_form, lmode = function() return 0 end, "trinity"
		S.TrinityRuns, S.TrinityBreak, S.TrinitySeen = function() return on9 end, function() return shown end, function() return 77 end
		for _, pad in ipairs({ true, false }) do
			local function t(down) return ptick(pad and (down and TRI or 0) or nil, not pad and down and IN_USE or 0) end
			on9 = false; fresh(); t(false); on9 = true; t(false); flashes, seenRc = 0, {}
			local c = t(true); check.eq(rc(c), true); check.eq(c:KeyDown(IN_USE), false); check.eq(flashes, 1, "the slot lights up"); t(false)
			shown = false; t(true); check.eq(flashes, 1, "nothing offered: no light"); shown = true; t(false)
		end
		on9 = false; for _ = 1, 14 do ptick(0) end; seenRc = {}
		check.eq(rc(ptick(TRI)), false, "it is over: Triangle is free again"); ptick(0)
		local c = cmd(0); c.SetUpMove = function(_, v) up = v end; padButtons = nil; move(c); check.eq(up, 77)
		local want = 312; S.TakeTrinity = function() local w = want; want = 0; return w end
		c = cmd(0, 0); move(c); check.eq(c.raw, 0); check.eq(want, 312); c = cmd(0); move(c); check.eq(c.raw, 251)
		fresh(); want, me.engine = 312, true; move(cmd(0)); check.eq(want, 0, "dropped where no command can carry it"); me.engine = false
		S.TrinityRuns, S.TrinityBreak, S.TrinitySeen, S.TakeTrinity = nil, nil, nil, nil
	end)
end)

check.run("a boss's command in the slot while Trinity or a Limit runs (Xigbar's scope begins in it): Triangle and E are the command's that is shown, never both; dark or gone: the Limit's again", function()
	withLimit(function()
		local sent, top = {}, nil
		local boss = { id = "boss_rc", action = "boss", cmd = 490, slot = 0, keys = { use = true } }
		S.ReactionSlot = { top = function() return top end }
		S.BossCmdPress = function(c) sent[#sent + 1] = c; return true end
		for _, kind in ipairs({ "trinity", "limit" }) do
			lmode = kind
			S.TrinityRuns, S.TrinityBreak = function() return kind == "trinity" end, function() return kind == "trinity" end
			me.GetKS_form = function() return kind == "limit" and 3 or 0 end
			for _, pad in ipairs({ true, false }) do
				local w = kind .. (pad and " pad" or " key")
				local function t(down) return ptick(pad and (down and TRI or 0) or nil, not pad and down and IN_USE or 0) end
				top = nil; fresh(); t(false); seenRc, sent = {}, {}
				check.eq(rc(t(true)), true, w); check.eq(#sent, 0); top = boss; t(true); check.eq(#sent, 0, w .. ": held as it comes: no press"); t(false)
				for _ = 1, 14 do t(false) end; seenRc = {}
				local c = t(true); check.eq(#sent, 1, w); check.eq(sent[1], 490); check.eq(rc(c), false, w .. ": not the Limit's too"); check.eq(c:KeyDown(IN_USE), false)
				top = nil; check.eq(rc(t(true)), false, w .. ": still held as it goes: no press"); t(false); check.eq(rc(t(true)), true, w .. ": its own again"); t(false)
				for _ = 1, 14 do t(false) end; seenRc = {}
				top = { id = "boss_rc", action = "boss", cmd = 490, slot = 0, keys = { use = true }, dim = true }
				check.eq(rc(t(true)), true, w .. ": a dark one takes no button"); check.eq(#sent, 1); t(false)
			end
		end
		S.ReactionSlot, S.BossCmdPress, S.TrinityRuns, S.TrinityBreak = nil, nil, nil, nil
	end)
end)

check.run("his script takes the controls while the second menu page is open: nothing is chosen meanwhile, nor by a button that is still held when they come back", function()
	local off, top, sent = false, nil, 0
	S.BossNoControl = function() return off end
	S.ReactionSlot = { top = function() return top end }
	S.BossCmdPress = function() sent = sent + 1; return true end
	local was, seen = S.CMenuPress, 0
	S.CMenuPress = function(ev) if ev.confirm or ev.attack_key or ev.left then seen = seen + 1 end return was(ev) end
	local function t(b, pad) padButtons = pad; local c = cmd(b); c.ClearMovement, c.ClearButtons = function() end, function(s) s.b = 0 end; move(c); return c end
	for _, way in ipairs({ { 0, CIRCLE + TRI }, { IN_ATTACK + IN_USE, nil } }) do
		fresh(); t(0, 0); sent, seen, off = 0, 0, true
		for _ = 1, 3 do check.eq(t(way[1], way[2]).b, 0) end
		check.eq(seen, 0); off, top = false, { id = "boss_rc", action = "boss", cmd = 490, slot = 0, keys = { use = true } }
		t(way[1], way[2]); check.eq(seen, 0, "held since then"); check.eq(sent, 0, "nor his command")
		t(0, 0); t(way[1], way[2]); check.eq(seen, 1, "a new press"); check.eq(sent, 1); top = nil; t(0, 0)
	end
	S.CMenuPress, S.BossNoControl, S.ReactionSlot, S.BossCmdPress = was, nil, nil, nil
end)

check.run("test_cl_input_react_held", function()
	withLimit(function()
		lmode = "idle"
		local c = ptick(nil, IN_USE); check.eq(c:KeyDown(IN_USE), true, "outside a Limit E is +use"); check.eq(rc(c), false)
		lmode = "limit"; c = ptick(nil, IN_USE); check.eq(rc(c), false, "held when it starts: no press"); check.eq(c:KeyDown(IN_USE), false)
		ptick(0); ptick(nil, IN_USE); lmode = "idle"; c = ptick(nil, IN_USE)
		check.eq(c:KeyDown(IN_USE), false, "taken until it is let go"); ptick(0)
		check.eq(ptick(nil, IN_USE):KeyDown(IN_USE), true, "as main again")
	end)
end)

check.run("test_cl_input_shortcut_limit_runs", function() -- L1 + Triangle while a Limit runs is the shortcut, never the follow-up (EXE)
	withMagic(function() withLimit(function()
		for _, magic in ipairs({ true, false }) do
			S.LimitShort, magicOn = function() return true end, magic
			fresh(); seenRc = {}; casts = {}
			check.eq(rc(ptick(L1)), false); check.eq(rc(ptick(L1 + TRI)), false, "no follow-up"); check.eq(casts[1], "1pad")
			ptick(0); check.eq(rc(ptick(TRI)), true, "L1 let go: the follow-up"); check.eq(#casts, 1); ptick(0)
		end
		S.LimitShort = nil
	end) end)
end)

check.run("test_cl_input_react_live_and_duel", function()
	withLimit(function()
		local sent, lp = 0, 0
		_G.net = { Start = function() sent = sent + 1 end, WriteUInt = function() end, WriteEntity = function() end, SendToServer = function() end }
		S.ReactionSlot = { top = function() return { id = "duel_prompt", action = "req", keys = { use = true } } end }
		S.TakeLivePress = function() local v = lp; lp = 0; return v end
		lp = TRI; check.eq(rc(ptick(0)), true, "a short live tap"); check.eq(sent, 0)
		check.eq(rc(ptick(TRI)), true); check.eq(sent, 0, "no duel request")
		_G.RealTime = function() return 5 end -- (past the duel's own resend gap)
		lmode = "idle"; ptick(TRI); check.eq(sent, 0, "the held button neither"); ptick(0); ptick(TRI); check.eq(sent, 1, "main")
		S.ReactionSlot, S.TakeLivePress = nil, nil
	end)
end)

check.run("the tram's reaction command: the press goes in the command, once a press, with E or Triangle; E stays his where nothing is offered", function()
	withLimit(function()
		local sent, used = 0, 0
		_G.net = { Start = function() sent = sent + 1 end, WriteUInt = function() end, WriteEntity = function() end, SendToServer = function() end }
		lmode = "idle"
		local offered = { id = "tram_rc", action = "tram", keys = { use = true } }
		S.ReactionSlot, S.CMenuRcUsed = { top = function() return offered end }, function() used = used + 1 end
		for _, way in ipairs({ { TRI }, { nil, IN_USE } }) do
			fresh() seenRc = {} ptick(0)
			local n = 0
			for i = 1, 30 do
				local c = ptick(i <= 5 and way[1] or 0, i <= 5 and way[2] or nil)
				if rc(c) then n = n + 1 end
				check.eq(c:KeyDown(IN_USE), false, "GMod does not see it")
				if i == 3 then offered = nil end -- (it is offered no more: the press still arrives)
				if i == 5 then offered = { id = "tram_rc", action = "tram", keys = { use = true } } end
			end
			check.eq(n >= 1, true) offered = { id = "tram_rc", action = "tram", keys = { use = true } }
		end
		check.eq(used, 2) check.eq(sent, 0)
		offered = { id = "tram_rc", keys = { use = true }, dim = true } fresh() seenRc = {} ptick(0) check.eq(rc(ptick(TRI)), false, "dark: nothing") ptick(0)
		offered = nil fresh() seenRc = {} ptick(0) check.eq(rc(ptick(TRI)), false) ptick(0) check.eq(ptick(nil, IN_USE):KeyDown(IN_USE), true)
		S.ReactionSlot, S.CMenuRcUsed = nil, nil
	end)
end)

check.run("test_cl_input_react_not_in_the_form", function() -- limit review 10: no pad read while he is not in Limit Form
	withLimit(function()
		local reads, read = 0, S.Pad.Read
		ptick(0); S.Pad.Read = function(...) reads = reads + 1 return read(...) end
		ptick(TRI); local with = reads
		me.GetKS_form = function() return 0 end; lmode = "idle"; ptick(0); reads = 0
		ptick(TRI); check.eq(reads < with, true, "one read less: " .. reads .. " / " .. with)
		me.GetKS_form = function() return 3 end
	end)
end)

-- items + magic: one press = one cast / one item, with the item slot editor opened in the middle of a spell's 12 commands
local function withItems(f)
	withMagic(function()
		local picked, open = 0, false
		S.ItemsMenuInput = function() return open end
		S.TakeItem = function() local p = picked; picked = 0; return p end -- (cl_items.lua)
		S.ItemPickDrop = function() picked = 0 end
		local mem, sent, items = 0, 0, {}
		local function send(n, pad, lost) -- n real commands, as the server's mover counts them; lost(i) = this one never arrives
			for i = 1, n do
				padButtons = pad or 0
				local c = cmd(0)
				move(c)
				local v = 0
				if not (lost and lost(i)) then v, mem = PH.press(mem, PH.from_impulse(c.raw)) end
				if v > 240 then sent = sent + 1 elseif v ~= 0 then items[#items + 1] = v end
			end
		end
		f(send, function() return sent, items end, function(v) open = v end, function(i) picked = i end)
		S.ItemsMenuInput, S.TakeItem, S.ItemPickDrop = nil, nil, nil
	end)
end
check.run("test_cl_input_editor_over_a_spells_commands", function()
	withItems(function(send, got, open)
		send(1, L1); send(3, L1 + CROSS); check.eq((got()), 1)
		open(true); send(20); open(false); send(20)
		check.eq((got()), 1, "the rest of the 12 commands is no second cast when the editor closes")
	end)
end)
check.run("test_cl_input_spell_first_then_the_item", function()
	withItems(function(send, got, _, pick)
		send(1, L1); pick(231); send(1, L1 + CROSS)
		local s, i = got(); check.eq(s, 1, "the spell went out"); check.eq(#i, 0, "the item waits")
		send(20); s, i = got(); check.eq(s, 1); check.eq(#i, 1, "then goes out, once"); check.eq(i[1], 231)
	end)
end)
check.run("test_cl_input_item_and_spell_presses_over_a_bad_line", function()
	for k = 1, 11 do -- the first k commands of each press never arrive
		withItems(function(send, got, _, pick)
			local function bad(i) return i <= k end
			send(1, L1); pick(233); send(14, L1, bad); pick(233); send(14, L1, bad); send(14, L1 + CROSS, bad); send(1, L1); send(14, L1 + CROSS, bad)
			local s1, i1 = got(); check.eq(s1, 2, "spells, lost " .. k); check.eq(#i1, 2, "items, lost " .. k)
		end)
	end
end)

check.run("D-BOSS-32: every action button tells the intro camera, and still does its own work", function()
	fresh()
	local n = 0
	local on = true
	KH2Sora.BossIntroPress, KH2Sora.BossIntroOn = function() n = n + 1 end, function(p) return p == me and on end
	for _, k in ipairs({ IN_ATTACK, IN_JUMP, IN_SPEED, IN_ATTACK2, IN_USE, IN_RELOAD }) do
		tick(0); local was = n
		local a, j = tick(k)
		check.eq(n, was + 1, "key " .. k)
		if k == IN_ATTACK then check.eq(a, true, "he still attacks") elseif k == IN_JUMP then check.eq(j, true, "he still jumps") end
		tick(k); check.eq(n, was + 1, "held: once")
	end
	for _, b in ipairs({ 0x1, 0x2, 0x4, 0x8, 0x20, 0x2000 }) do
		tick(0, 0); local was = n
		tick(0, b); check.eq(n, was + 1, "pad " .. b)
	end
	tick(0, 0); local was = n
	tick(IN_FORWARD, 0x10); check.eq(n, was, "moving and L1 alone: nothing")
	-- N2: no intro: nothing is read; a button held when one starts is not new, the next press is
	on = false; tick(0, 0); tick(IN_JUMP, 0x4); check.eq(n, was, "no intro")
	on = true; tick(IN_JUMP, 0x4); check.eq(n, was, "held since before the start")
	tick(0, 0); tick(IN_JUMP, 0); check.eq(n, was + 1, "a new press")
	on = false; tick(0, 0); on = true; tick(IN_ATTACK, 0); check.eq(n, was + 1, "what was kept from the last fight is cleared")
	KH2Sora.BossIntroPress, KH2Sora.BossIntroOn = nil, nil
	tick(0); tick(IN_JUMP) -- without the boss files: no error
end)

check.run("D-BOSS-581: while the HUD comes in after a start scene every button that goes down tells it, R1, L1 and the D-pad too; what is held or the stick does not", function()
	fresh()
	local n, comes = 0, true
	KH2Sora.HudComes, KH2Sora.HudPress = function() return comes end, function() n = n + 1 end
	tick(IN_ATTACK, 0x20); check.eq(n, 0, "held since the scene"); tick(IN_ATTACK, 0x20); check.eq(n, 0)
	for _, b in ipairs({ 0x1, 0x2, 0x4, 0x8, 0x10, 0x20, 0x40, 0x80, 0x100, 0x1000, 0x8000 }) do
		tick(0, 0); n = 0; tick(0, b); check.eq(n, 1, "pad " .. b); tick(0, b); check.eq(n, 1, "held")
	end
	for _, k in ipairs({ IN_ATTACK, IN_JUMP, IN_ATTACK2, IN_USE, IN_RELOAD, IN_SPEED, IN_WALK, IN_BULLRUSH }) do tick(0, 0); n = 0; tick(k, 0); check.eq(n, 1, "key " .. k) end
	tick(0, 0); n = 0; tick(IN_FORWARD, 0); check.eq(n, 0, "he only moves")
	comes = false; tick(0, 0); tick(IN_JUMP, 0x1); check.eq(n, 0, "nothing comes"); comes = true; tick(IN_JUMP, 0x1); check.eq(n, 0, "held since before")
	KH2Sora.HudComes, KH2Sora.HudPress = nil, nil
	tick(0, 0)
end)

check.run("KH2's start scene (Data Axel plan Task 20): the held player's commands are empty; the press that skips it goes through, and everything after it", function()
	fresh(); on = false
	local holds, taps = true, 0
	KH2Sora.BossIntroOn, KH2Sora.BossIntroPress, KH2Sora.BossIntroHolds = function() return true end, function() taps = taps + 1; holds = false end, function() return holds end
	local function send(k, pad)
		padButtons = pad
		local c = cmd(k); local moved = true
		c.ClearMovement, c.ClearButtons = function() moved = false end, function(s) s:SetButtons(0) end
		c:SetImpulse(7)
		move(c); return moved, c:GetButtons(), c.raw
	end
	send(0)
	for _, k in ipairs({ IN_FORWARD, IN_WALK, 0 }) do
		local moved, b, imp = send(k); check.eq(moved, false); check.eq(b, 0); check.eq(imp, 0); check.eq(taps, 0, "going is no skip")
	end
	for _, k in ipairs({ IN_ATTACK, IN_JUMP, IN_ATTACK2 }) do
		holds, taps = true, 0; send(0); send(0)
		local moved, b = send(k); check.eq(taps, 1); check.eq(moved, true, "free with that command")
		if k == IN_ATTACK then check.eq(bit.band(b, IN_ATTACK) ~= 0, true, "and it is an attack, as before") end
		moved = send(IN_FORWARD); check.eq(moved, true)
	end
	KH2Sora.BossIntroOn, KH2Sora.BossIntroPress, KH2Sora.BossIntroHolds = nil, nil, nil
	padButtons = nil; tick(0)
end)

-- Garry's Mod's movement has him on a ladder or in water (sh_engmove.lua): it knows no pad
check.run("a ladder and water: the pad's stick and jump go into the command as keys would; down in the water is Square or Ctrl", function()
	local read, way, lx, ly, cam = KH2Sora.Pad.Read, "water", 0, 0, true
	KH2Sora.Pad.Read = function() return padButtons and { buttons = padButtons, lx = lx, ly = ly, rx = 0, ry = 0, l2 = 0, r2 = 0 } end
	KH2Sora.EngineWay, KH2Sora.CameraActive = function() return way end, function() return cam end
	local function go(keys, pad)
		padButtons = pad
		local c = cmd(keys)
		c.f, c.s, c.u = "own", "own", "own"
		c.SetForwardMove, c.SetSideMove, c.SetUpMove = function(s, v) s.f = v end, function(s, v) s.s = v end, function(s, v) s.u = v end
		move(c)
		return c
	end
	fresh(); me.engine = true
	local c = go(IN_FORWARD + IN_JUMP + IN_SPEED); check.eq(c.f, "own"); check.eq(c.s, "own"); check.eq(c.u, "own"); check.eq(c.b, IN_FORWARD + IN_JUMP + IN_SPEED, "the keys are the engine's own")
	ly = 1; c = go(0, CROSS); check.eq(c.f, 10000); check.eq(c.s, 0); check.eq(c:KeyDown(IN_JUMP), true); check.eq(c:KeyDown(IN_FORWARD), true); check.eq(c:KeyDown(IN_BACK), false)
	lx, ly = -1, -1; c = go(0, 0); check.eq(c.f, -10000); check.eq(c.s, -10000); check.eq(c:KeyDown(IN_BACK), true); check.eq(c:KeyDown(IN_MOVELEFT), true); check.eq(c:KeyDown(IN_JUMP), false)
	lx, ly = 0.1, 0.1; c = go(IN_FORWARD, 0); check.eq(c.f, "own", "inside the dead zone: the keys")
	lx, ly = 0, 0; c = go(0, 0x4); check.eq(c.u, -10000, "Square"); check.eq(c:KeyDown(IN_SPEED), false)
	c = go(IN_DUCK); check.eq(c.u, -10000); check.eq(c:KeyDown(IN_DUCK), false)
	cam = false; c = go(IN_DUCK); check.eq(c.u, "own", "without the KH2 camera he dives where he looks"); check.eq(c:KeyDown(IN_DUCK), true)
	cam, way = true, "ladder"; c = go(IN_DUCK, 0x4); check.eq(c.u, "own")
	way, ly = nil, 1; c = go(0, CROSS); check.eq(c.f, "own", "noclip, a seat: as before"); check.eq(c.b, 0)
	KH2Sora.Pad.Read, KH2Sora.EngineWay, KH2Sora.CameraActive, me.engine = read, nil, nil, false
end)

check.run("on the skateboard: his buttons go to the game as the board's, whatever he holds; no lock-on, spell, item, Drive picker, second fire, reload or use", function()
	fresh(); padButtons = nil
	local ride, sent, ran, toggled = "board_roll", 0, {}, 0
	S.BoardMode = function() return ride end
	S.DriveMenuToggle, S.DriveMenuOpen = function() toggled = toggled + 1 end, function() return false end
	_G.net = { Start = function() sent = sent + 1 end, WriteUInt = function() end, WriteEntity = function() end, SendToServer = function() end }
	local menuOn = S.CMenuTakes
	S.CMenuTakes = function() return false end -- (cl_cmenu.lua while he rides)
	withMagic(function()
		for _, kb in ipairs({ true, false }) do
			on, me.kb = kb, kb
			local function t(pad, keys) ptick(0); ptick(0); return (ptick(pad, keys)) end
			for _, way in ipairs({ { CIRCLE }, { nil, IN_ATTACK } }) do
				local c = t(way[1] or 0, way[2]); check.eq(c:KeyDown(IN_BULLRUSH), true, "attack"); check.eq(c:KeyDown(IN_ATTACK), false, "never the weapon's own")
			end
			check.eq(t(CROSS):KeyDown(IN_JUMP), true); check.eq(t(SQUARE):KeyDown(IN_SPEED), true); check.eq(t(nil, IN_JUMP):KeyDown(IN_JUMP), true)
			local c = t(0, IN_ATTACK2 + IN_RELOAD + IN_USE); check.eq(c.b, 0)
			c = t(0x20, 0); check.eq(band(c.b, bor(IN_ALT1, IN_WEAPON1, IN_WEAPON2)), 0, "R1 locks nothing"); c = t(0x10, 0); check.eq(c.b, 0, "L1 reloads nothing")
			casts = {}; c = t(L1 + CROSS); check.eq(#casts, 0); check.eq(c:KeyDown(IN_JUMP), true, "L1 held: still the jump"); check.eq(l1on, false)
			taken = 3; c = t(0); check.eq(c.raw, 0, "a spell picked before goes")
			t(0x1000); check.eq(toggled, 0, "D-pad Up")
		end
	end)
	S.CMenuTakes = menuOn
	ride = nil; on, me.kb = true, true; ptick(0); check.eq(ptick(CIRCLE):KeyDown(IN_ATTACK), true, "off again: an attack"); ptick(0)
	-- the two reaction commands
	_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
	S.AnimPick = { mode_name = function(v) return v end }
	local e = { id = "board_rc", action = "board", ent = { EntIndex = function() return 77 end }, keys = { use = true } }
	S.ReactionSlot = { top = function() return e end }
	for _, way in ipairs({ { TRI }, { 0, IN_USE } }) do
		ptick(0); ptick(0); local c = ptick(way[1], way[2]); check.eq(c:KeyDown(IN_USE), false); ptick(way[1], way[2])
	end
	check.eq(table.concat(ran, "|"), "kh2sora_board_hop 77|kh2sora_board_hop 77", "one a press"); check.eq(sent, 0)
	ran, e = {}, { id = "town_door", action = "town", keys = { use = true } } -- (cl_towndoor.lua)
	for _, way in ipairs({ { TRI }, { 0, IN_USE } }) do
		ptick(0); ptick(0); local c = ptick(way[1], way[2]); check.eq(c:KeyDown(IN_USE), false, "Use is the door's"); ptick(way[1], way[2])
	end
	check.eq(table.concat(ran, "|"), "kh2sora_town_door|kh2sora_town_door", "one a press"); check.eq(sent, 0)
	ptick(0); ptick(0); ptick(CROSS); check.eq(#ran, 2, "no other button")
	ride, e = "board_roll", { id = "board_rc", action = "tram", keys = { use = true } }
	seenRc = {}; ptick(0); ptick(0); check.eq(rc((ptick(TRI))), true, "Grind: in the command")
	S.ReactionSlot, S.BoardMode, S.AnimPick, S.DriveMenuToggle, S.DriveMenuOpen = nil, nil, nil, nil, nil
end)

check.run("the boss's script has taken the controls (func_obj_control_off): an idle command, nothing is kept for later", function()
	fresh(); padButtons = nil
	KH2Sora.BossNoControl = function() return true end
	local c = cmd(bor(B.IN_ATTACK, B.IN_JUMP, B.IN_FORWARD)); c.fwd = 400
	function c:ClearMovement() self.fwd = 0 end
	function c:ClearButtons() self.b = 0 end
	move(c)
	check.eq(c.b, 0); check.eq(c.fwd, 0); check.eq(c.raw, 0)
	KH2Sora.BossNoControl = function() return false end
	check.eq((tick(B.IN_JUMP)), false); check.eq(select(2, tick(B.IN_JUMP)), true)
	KH2Sora.BossNoControl = nil
end)
