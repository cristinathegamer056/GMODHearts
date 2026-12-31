-- Controller / keyboard input for Sora (Task 12). Client. While the local player is Sora, CreateMove writes the left
-- stick into the command (core/movemath.lua encode_stick: forward = y, side = x, -1..1 x 10000, raw; sh_move.lua runs it
-- through core/stick.lua) and the jump into IN_JUMP.
-- Sources, first that applies:
--   1. live test input (cl_live.lua KH2Sora.GetLiveInput(), while a live stick / press runs): REPLACES the rest
--      (stick, the layout's jump button); a live jump-button press (KH2Sora.TakeLivePress) always reaches one
--      command, even when its release came in the same frame;
--   2. the pad (KH2Sora.Pad.Read(); kh2sora_debug_nopad 1 makes it count as absent): its left stick when it is out of
--      KH2's dead zone, else the keyboard's; jump = kh2sora_layout's jump button (Cross by default) or the jump key;
--   3. the keyboard: a digital stick from +forward / +back / +moveleft / +moveright, the walk key (+walk) = 0.5 tilt;
--      jump = +jump.
-- Phase 3 task 8, only while the Keyblade (weapon_kh2_keyblade) is out (with another weapon mouse 1 / 2 stay its own;
-- weapons task 8 below):
--   attack = IN_ATTACK: mouse 1 (the engine's own bit), OR the pad's / a live attack role (core/buttons.lua: jp Circle,
--     west Cross), OR a live attack press (one command);
--   lock-on toggle / switch = presses that go out in 12 commands and count once (core/presshold.lua: a command the server
--     drops loses nothing): IN_ALT1 = toggle, IN_WEAPON1 = switch right, IN_WEAPON2 = switch left (sh_move.lua counts them).
--     Sources: the pad's R1 press (toggle); R2 held (pad r2 >= R2_HELD, GUESS)
--     + a right-stick flick (a plain flick while locked does NOT switch, project decision), via Btn.flick (Params flickOn / flickOff,
--     GUESS); mouse 2 via Btn.mouse_lock (press = lock at once; with a lock, release = unlock unless a quick mouse
--     sweep while held switched; sweep = |mouse x| >= MOUSE_FLICK_ON counts in a frame, GUESS); a live R1 press. Events
--     seen on scratch frames wait for the next real command. The raw bits of these keys and IN_ATTACK2 are taken out.
-- Weapons task 10 (W7): with kh2sora_feature_weapons 1 and kh2sora_feature_lockon 1 every other weapon can lock too
--   (KH2Sora.LockWeapon): toggle = the pad's R1 press, a live R1 press or mouse 3 (MOUSE_MIDDLE, not while the cursor is
--   out); switch = R2 held + a right-stick flick; the same keys and the same hold as above. IN_ATTACK2 (mouse 2, pad L2) stays
--   the weapon's secondary.
-- Weapons task 8 (project decision), only with kh2sora_feature_weapons 1 and another GMod weapon out (KH2Sora.WeaponKind not
--   nil): the pad's / a live attack role (and a live attack press) also sets IN_ATTACK, so a combo melee weapon swings
--   the KH2 combo (sh_weapons.lua moves IN_ATTACK to IN_BULLRUSH for it) and a gun fires; the pad's L2 (trigger >=
--   R2_HELD, live bit 0x10000) sets IN_ATTACK2 (the weapon's secondary) and L1 sets IN_RELOAD (both buttons: the
--   our choice, s6, weapons task 8 fix 1). Mouse 1 / mouse 2 / R stay the engine's own bits. With the feature 0 nothing changes (as before).
-- Logs "kh2sora: INPUT src=live|pad|keyboard" when the source changes; with kh2sora_debug_move 1 also
-- "kh2sora: INPUT cmd=%d st=%.2f,%.2f jump=%d atk=%d kb=%d" when the stick, the jump or the attack in a sent command
-- changes (kb = the Keyblade is out).
-- and "kh2sora: LOCKCMD sent n=%d lock=%d sw=%d" at the first command of a lock / switch press.
-- GMod's own joystick layer (ConVar `joystick`, FCVAR_ARCHIVE) would read the same pad a second time (view turn,
-- binds). We never write it (it would end up in the user's config.cfg; project decision): while Sora is active and
-- `joystick` is not 0, we log once and tell the player once per session to set `joystick 0`. The engine applies the
-- joystick's view turn to the view angles before CreateMove and Lua cannot tell it apart from the mouse's, so it is
-- not filtered here. The move axes and the jump never come from it (this file overwrites them).
-- Without the kh2pad module (cl_pad.lua, KH2Sora.EnginePad()) that layer is our source: no such advice then, its binds are held back
-- in PlayerBindPress, and its view turn never shows: the KH2 camera sets its own angles, the shoulder camera takes the turn out (cl_camera.lua).
-- Logs: "kh2sora: JOY joystick=%s joystick_force_disabled=%s" at load, "kh2sora: JOY warning: joystick=%s while Sora
-- (set joystick 0)" once per session.
-- HUD H2 task 12: while KH2's command menu takes input (KH2Sora.CMenuTakes, cl_cmenu.lua: kh2sora_feature_hud 1, the bake,
--   the Keyblade out) the D-pad, the layout's confirm / cancel, +attack and +jump go through it first (cmenuInput below):
--   IN_ATTACK leaves only for a press that ran the Attack row, IN_JUMP not for one that closed the Drive page. With the
--   feature 0 nothing here runs.
-- The skateboard (KH2Sora.BoardMode, core/board.lua): while he rides his attack goes out as IN_BULLRUSH whatever he holds, jump and roll as ever; no lock-on, spell, item, Drive
--   picker, second fire, reload or Use. The menu takes nothing then (cl_cmenu.lua CMenuTakes). "Hop On" (action "board") runs kh2sora_board_hop <entity>.
-- KH2Sora.InputDevice = "pad" | "keyboard" | "live": the last device that did something (the HUD's button glyphs).
KH2Sora = KH2Sora or {}
local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local M = include("kh2sora/core/movemath.lua")
assert(M, "kh2sora: core/movemath.lua did not load")
local Stick = include("kh2sora/core/stick.lua")
assert(Stick, "kh2sora: core/stick.lua did not load")

local band, bor, bnot = bit.band, bit.bor, bit.bnot
local Btn = include("kh2sora/core/buttons.lua")
assert(Btn, "kh2sora: core/buttons.lua did not load")
-- Jump = KH2's cancel / jump role (`db`), per layout (core/buttons.lua): Japanese (default, our choice s2)
-- Cross jumps and Circle confirms; `kh2sora_layout west` = Western KH2 (Circle jumps, Cross confirms; project decision).
local cvLayout = CreateClientConVar("kh2sora_layout", Btn.DEFAULT, true, false,
	"KH2 face buttons: jp = Circle confirm, Cross jump / cancel (default); west = Cross confirm, Circle jump / cancel")
if KH2Sora.LAYOUT_CVAR then cvLayout = GetConVar(KH2Sora.LAYOUT_CVAR) or cvLayout end -- (cl_pad.lua: without our module one of its own)
local function jumpMask() return Btn.roles(cvLayout:GetString()).jump end
local function rollMask() return Btn.roles(cvLayout:GetString()).roll end -- Square in both layouts

local Params = include("kh2sora/core/params.lua")
assert(Params, "kh2sora: core/params.lua did not load")
local function attackMask() return Btn.roles(cvLayout:GetString()).attack end
local FLICK_ON, FLICK_OFF = Params.flickOn.value, Params.flickOff.value -- GUESS (Kairi)
local R2_HELD = 0.5 -- pad trigger 0..1 counted as held (GUESS)
local LIVE_R2 = 0x20000 -- cl_live.lua's R2 bit
local LIVE_L2 = 0x10000 -- cl_live.lua's L2 bit
local PAD_L1 = 0x0010 -- cl_pad.lua Pad.BTN.L1
local MOUSE_FLICK_ON, MOUSE_FLICK_OFF = 30, 5 -- mouse x counts per frame: a quick sweep / calm again (GUESS)
local lockMouse, lockFlick = {}, {} -- Btn.mouse_lock / Btn.flick states
local lastR1 = false
local lastM3 = false -- mouse 3 (weapons task 10: the lock toggle of a non-Keyblade weapon)
local cvLockon = GetConVar("kh2sora_feature_lockon")
local pend = { lock = false, sw = 0 } -- events waiting for a real command
local PressHold = include("kh2sora/core/presshold.lua")
assert(PressHold, "kh2sora: core/presshold.lua did not load")
local lockSend = PressHold.lock_sender()
local cvDebugLock = GetConVar("kh2sora_debug_move")
-- buttons b with the lock / switch presses in it; their raw keys never leave
local function lockButtons(cmd, b)
	if cmd:CommandNumber() == 0 then return band(b, bnot(PressHold.MASK)) end
	local lock, sw = pend.lock, pend.sw
	pend.lock, pend.sw = false, 0
	if (lock or sw ~= 0) and cvDebugLock and cvDebugLock:GetBool() then
		KH2Sora.Log("LOCKCMD sent n=%d lock=%d sw=%d", cmd:CommandNumber(), lock and 1 or 0, sw)
	end
	return PressHold.put(lockSend, b, lock, sw, cmd:CommandNumber())
end

local cvNoPad = CreateClientConVar("kh2sora_debug_nopad", "0", false, false,
	"1 = act as if no controller is connected (tests the keyboard path)", 0, 1)
-- TEST ONLY (phase 3 task 11, live tests; default 0 = no effect): a right-stick x for the live input path (copies have
-- no pad; drives the R2 + flick switch) and mouse x counts added to every command (drives the mouse-2 sweep switch).
local cvTestRx = CreateClientConVar("kh2sora_test_rx", "0", false, false, "TEST ONLY: right stick x while a live input runs", -1, 1)
local cvTestMx = CreateClientConVar("kh2sora_test_mousex", "0", false, false, "TEST ONLY: mouse x counts added to each command", -1000, 1000)

-- ---------------------------------------------------------------- spell shortcuts (magic task 9, cl_magic.lua)
-- L1 held + a fresh face button = a shortcut (core/shortcut.lua), before everything else: scHide = the face buttons the duel slot, the
-- Drive picker, the command menu, the jump, the roll and the attack do not see in this command (0 with kh2sora_feature_magic 0, but in Limit
-- Form: there the slots are its four commands, D-LIM-23, asked of the server by cl_magic.lua and never in a command). A spell's press
-- (also cl_magic.lua's keyboard ones and the Magic page's) goes into the command's impulse.
local Shortcut = include("kh2sora/core/shortcut.lua")
assert(Shortcut, "kh2sora: core/shortcut.lua did not load")
local scHide = 0
local scL, scSt = Shortcut.new(), {}

-- behind a full screen (the ability screen, the item slot editor): the rest of a spell's commands goes, no shortcut page, and a button
-- held since then is no press afterwards
local function pickDrop() -- a spell / an item picked where no command can carry it
	if KH2Sora.TakeCast then KH2Sora.TakeCast() end
	if KH2Sora.ItemPickDrop then KH2Sora.ItemPickDrop() end
	if KH2Sora.TakeGesture then KH2Sora.TakeGesture() end
	if KH2Sora.TakeTrinity then KH2Sora.TakeTrinity() end
end
local function rides(ply) return KH2Sora.BoardMode ~= nil and KH2Sora.BoardMode(ply) ~= nil end
local function castIdle()
	pickDrop()
	if KH2Sora.ShortcutL1 then KH2Sora.ShortcutL1(false) end
	scHide, scL.last, scL.strip = 0, 0xFFFF, 0
end

local function castInput(ply, lp, real)
	if rides(ply) then return castIdle() end
	if not (KH2Sora.MagicOn and KH2Sora.MagicOn() or KH2Sora.LimitShort and KH2Sora.LimitShort(ply)) then -- (Limit Form's own shortcuts need no Magic)
		scHide = 0
		if KH2Sora.ShortcutL1 then KH2Sora.ShortcutL1(false) end
		scL.last, scL.strip = 0xFFFF, 0 -- a button held when it comes on is no press
		return
	end
	local held = 0
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	local kb = KH2Sora.HasKeyblade and KH2Sora.HasKeyblade(ply) or false
	scSt.keyblade, scSt.gun_out = kb, not kb
	scSt.feature = not (KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply))
	scSt.picker_open = KH2Sora.DriveMenuOpen ~= nil and KH2Sora.DriveMenuOpen() and true or false
	local slot
	slot, scHide = Shortcut.step(scL, held, lp, scSt, real)
	KH2Sora.ShortcutL1(band(held, PAD_L1) ~= 0 and not scSt.picker_open)
	if slot then KH2Sora.MagicCast(slot, live and "live" or "pad") end
end

local cvDebugMove0 = GetConVar("kh2sora_debug_move")
-- one sender for spells and items (core/presshold.lua): a press goes out in some commands and counts once. A spell picked in the same
-- command goes first, the item waits for the next. Another impulse (the flashlight) keeps its command. Not asked behind a full screen
-- or where the engine moves him: that gap ends the press
local pickSend = PressHold.new()
local function sendPick(cmd)
	local id = KH2Sora.TakeCast and KH2Sora.TakeCast() or 0
	local pick = id ~= 0 and KH2Sora.MagicImpulse(id) or KH2Sora.TakeItem and KH2Sora.TakeItem() or 0
	if pick == 0 and KH2Sora.TakeGesture then pick = KH2Sora.TakeGesture() end -- sh_gesture.lua
	if pick == 0 and KH2Sora.TakeTrinity then pick = KH2Sora.TakeTrinity() end -- sh_trinity.lua
	local val, phase = PressHold.send(pickSend, pick, cmd:CommandNumber(), cmd:GetImpulse() ~= 0)
	if val == 0 then return end
	cmd:SetImpulse(PressHold.impulse(val, phase))
	if val > 300 or val == 239 or val == 240 then return end -- (a gesture: sh_gesture.lua logs what comes of it)
	if cvDebugMove0 and cvDebugMove0:GetBool() then KH2Sora.Log("%s=%d n=%d phase=%d", val > 240 and "CASTCMD sent id" or "ITEMCMD sent slot", val > 240 and val - 240 or val - 230, cmd:CommandNumber(), phase) end
end

-- limit task 10 (project decision 3): while the local Sora's Limit runs, Triangle (Y) / E asks for the follow-up: IN_GRENADE1 or
-- IN_GRENADE2 in turn, 12 commands each (Limit.react_send; sh_move.lua latches the edge), and nobody else sees the button. After castInput (L1 + Triangle stays the shortcut's),
-- before everything else. Outside Limit Form nothing is read or kept: exactly main.
local Limit = include("kh2sora/core/limit.lua")
assert(Limit, "kh2sora: core/limit.lua did not load")
local REACT_TRI = 0x0008 -- Pad.BTN.TRIANGLE (Xbox Y; the same bit in the live file)
local reactL = {}
local function reactInput(cmd, ply, lp)
	local trin = KH2Sora.TrinityRuns ~= nil and KH2Sora.TrinityRuns() -- Trinity Limit's Break is asked for the same way
	if not reactL.hold and not trin and (ply.GetKS_form and ply:GetKS_form() or 0) ~= Limit.FORM then -- (a button kept from the Limit is still hidden)
		reactL.tri, reactL.e, reactL.left = nil, nil, 0
		return
	end
	local AP = KH2Sora.AnimPick
	local lim = trin or AP ~= nil and ply.GetMode ~= nil and Limit.takes_react(AP.mode_name(ply:GetMode()))
	local e = KH2Sora.ReactionSlot and KH2Sora.ReactionSlot.top()
	local run = lim and not (e and e.action == "boss" and not e.dim) -- (a boss's command stands in the slot, before the Limit's: the button is what is shown, D-BOSS-471)
	local held = 0
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	held = band(held, bnot(scHide))
	local press, hide = Limit.react_input(reactL, run, band(held, REACT_TRI) ~= 0, cmd:KeyDown(IN_USE),
		band(lp, REACT_TRI) ~= 0, cmd:CommandNumber() ~= 0)
	if hide then
		cmd:RemoveKey(IN_USE)
		scHide = bor(scHide, REACT_TRI)
	end
	if not lim then reactL.left = 0 end -- the press ends with the Limit
	local key = cmd:CommandNumber() ~= 0 and Limit.react_send(reactL, press, cmd:CommandNumber()) or 0
	if key ~= 0 then cmd:SetButtons(bor(cmd:GetButtons(), key == 1 and IN_GRENADE1 or IN_GRENADE2)) end
	if press and KH2Sora.LimitPrompt and KH2Sora.LimitPrompt() and KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed(); KH2Sora.LimitPressed() end -- KH2's slot flashes, its row stays lit
	if press and trin and KH2Sora.TrinityBreak() and KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end
end

-- D-BOSS-32: any action button ends the boss fight's intro camera (cl_boss.lua); read before anything takes it, changed by nobody
local BossIntro = include("kh2sora/core/bossintro.lua")
assert(BossIntro, "kh2sora: core/bossintro.lua did not load")
local INTRO_KEYS = bor(IN_ATTACK, IN_ATTACK2, IN_JUMP, IN_SPEED, IN_USE, IN_RELOAD)
local introTap = {}
local function introInput(cmd, ply, lp)
	if not (KH2Sora.BossIntroOn and KH2Sora.BossIntroOn(ply)) then
		introTap.keys = nil -- the next intro starts fresh: a button held then is not new (BossIntro.tap)
		return
	end
	if cmd:CommandNumber() == 0 then return end
	local live, held = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput(), 0
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	if BossIntro.tap(introTap, cmd:GetButtons(), held, lp, INTRO_KEYS) then KH2Sora.BossIntroPress() end
end

-- while the HUD comes in after a start scene (cl_hud.lua HudCut): KH2 ends that with any button that goes down; the moving keys are its stick
local HUD_KEYS = bor(INTRO_KEYS, IN_DUCK, IN_WALK, IN_BULLRUSH)
local hudTap = {}
local function hudInput(cmd, lp)
	if not (KH2Sora.HudComes and KH2Sora.HudComes()) then hudTap.keys = nil return end
	if cmd:CommandNumber() == 0 then return end
	local live, held = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput(), 0
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	if BossIntro.tap(hudTap, cmd:GetButtons(), held, lp, HUD_KEYS, 0xFFFF) then KH2Sora.HudPress() end
end

local lastSrc = nil
local lastX, lastY, lastJump, lastAtk = 0, 0, false, false
local cvDebugMove = GetConVar("kh2sora_debug_move") -- sh_move.lua (replicated)

-- ---------------------------------------------------------------- duel reaction slot input (duel plan task 4)
-- The slot (cl_reaction.lua, KH2Sora.ReactionSlot.top()) says what the reaction key does (entry.action "req" /
-- "accept") and which GMod keys it consumes (entry.keys.use / .reload). Sources, all through this one function:
--   reaction = a fresh press of E (IN_USE; only while the entry takes E) or of Triangle (pad, or the live file's held
--     buttons / press, bit 0x0008 = Pad.BTN.TRIANGLE); decline (the invite only) = a fresh press of R (IN_RELOAD) or
--     D-pad Down (0x2000 = Pad.BTN.DOWN). Held buttons come from the live input while one runs, else the pad.
--   IN_USE / IN_RELOAD are removed from the command while the entry consumes them (also scratch commands), so GMod's
--   use / reload never see them; with no entry (or a usable thing under the crosshair: cl_reaction's E rule) they pass.
--   action "tram" (cl_towntram.lua): nothing is sent, the press goes in the command (IN_GRENADE1 / 2).
--   Edges are taken per real command; a key already held when the entry appears does not fire it.
-- Sends net "kh2sora_duel" (sv_duel.lua): UInt(3) op 1 req + Entity target, 2 accept, 3 decline. The server re-checks
-- everything. Log (always; a key press is rare): "kh2sora: duel: send req|accept|decline [<name>] (<key>)".
local DUEL_TRI, DUEL_DOWN = 0x0008, 0x2000 -- Pad.BTN.TRIANGLE / Pad.BTN.DOWN (cl_pad.lua; same bits in the live file)
local DUEL_OP = { req = 1, accept = 2, decline = 3 }
local DUEL_RESEND = 0.3 -- s, the same key cannot send twice faster (the server rate-limits too; GUESS)
local duelLast = { e = false, r = false, tri = false, down = false }
local duelSent = -1

local function duelSend(op, ent, key)
	if RealTime() - duelSent < DUEL_RESEND then return end
	duelSent = RealTime()
	net.Start("kh2sora_duel")
	net.WriteUInt(DUEL_OP[op], 3)
	if op == "req" then net.WriteEntity(ent) end
	NetEnd.server()
	if op ~= "decline" and KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end -- HUD H2: KH2's slot flashes
	KH2Sora.Log("duel: send %s%s (%s)", op, (op == "req" and IsValid(ent)) and (" " .. ent:Nick()) or "", key)
end

local tramL = {} -- the press goes in the command itself, as a Limit's follow-up does, so that his own PC foresees the jump (sh_move.lua)
local function duelInput(cmd, ply, lp)
	local RS = KH2Sora.ReactionSlot
	local e = RS and RS.top() or nil
	local keys = e and e.keys or {}
	local held = 0
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	held = band(held, bnot(scHide))
	local kE, kR = cmd:KeyDown(IN_USE), cmd:KeyDown(IN_RELOAD)
	if keys.use or tramL.e then cmd:RemoveKey(IN_USE) end
	if keys.reload then cmd:RemoveKey(IN_RELOAD) end
	if cmd:CommandNumber() == 0 then return end
	local tri, down = band(held, DUEL_TRI) ~= 0, band(held, DUEL_DOWN) ~= 0
	local eUp, rUp = kE and not duelLast.e, kR and not duelLast.r
	local triUp = (tri and not duelLast.tri) or band(lp, DUEL_TRI) ~= 0
	local downUp = (down and not duelLast.down) or band(lp, DUEL_DOWN) ~= 0
	duelLast.e, duelLast.r, duelLast.tri, duelLast.down = kE, kR, tri, down
	local onto = e ~= nil and e.action == "tram" and (triUp or eUp and keys.use == true)
	if onto or (tramL.left or 0) > 0 then
		local key = Limit.react_send(tramL, onto, cmd:CommandNumber())
		if key ~= 0 then cmd:SetButtons(bor(cmd:GetButtons(), key == 1 and IN_GRENADE1 or IN_GRENADE2)) end
	end
	tramL.e = kE and (tramL.e or onto and keys.use == true) or false -- E held on past the prompt (he is up there by now): GMod's own use does not get it
	if onto then
		if KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end
		return
	end
	if not e then return end
	if e.action == "board" then -- cl_board.lua: onto a parked board
		if triUp or eUp and keys.use then
			RunConsoleCommand("kh2sora_board_hop", tostring(e.ent:EntIndex()))
			if KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end
		end
	elseif e.action == "town" then -- cl_towndoor.lua
		if triUp or eUp and keys.use then
			RunConsoleCommand("kh2sora_town_door")
			if KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end
		end
	elseif e.action == "boss" and (triUp or (eUp and keys.use)) then -- plan 3 Task 5: a boss's reaction command (cl_bosshud.lua)
		if KH2Sora.BossCmdPress then KH2Sora.BossCmdPress(e.cmd, e.slot or 0, triUp and "triangle" or "E") end
	elseif e.action and (triUp or (eUp and keys.use)) then
		duelSend(e.action, e.ent, triUp and "triangle" or "E")
	elseif e.id == "duel_invite" and (downUp or (rUp and keys.reload)) then
		duelSend("decline", nil, downUp and "down" or "R")
	end
end

-- ---------------------------------------------------------------- Drive picker input (drive task 10, cl_drive.lua)
-- Only with kh2sora_feature_drive 1 (0 = returns 0 at once: exactly main). D-pad Up (0x1000) fresh press = open / close
-- (KH2Sora.DriveMenuToggle("pad"); GUESS key, research R8). While the picker is open: the layout's confirm button
-- (jp Circle / west Cross) confirms, Triangle closes, D-pad Down moves (fresh presses, held pad / live buttons or a live
-- press), E (IN_USE) confirms; IN_USE is removed from the command and the returned mask (confirm | Triangle | Down) is
-- taken out of the pad / live attack, so nothing else sees them (a button that closed it stays taken until released).
-- The mouse wheel: cl_drive.lua PlayerBindPress.
-- R16: the picker never opens, and closes, while an entry of the reaction slot takes the button; a dark one without an action does not (cl_drive.lua duelSlot).
local DRV_UP, DRV_DOWN, DRV_TRI = 0x1000, 0x2000, 0x0008 -- Pad.BTN.UP / DOWN / TRIANGLE (same bits in the live file)
local cvDriveOn = GetConVar("kh2sora_feature_drive")
local drvLast = { up = false, down = false, tri = false, conf = false, e = false, swallow = 0 }

local function driveInput(cmd, lp)
	if not (cvDriveOn and cvDriveOn:GetBool()) or not KH2Sora.DriveMenuToggle then return 0 end
	local board = rides(LocalPlayer())
	if board and KH2Sora.DriveMenuOpen() then KH2Sora.DriveMenuClose("board") end
	if board or KH2Sora.CMenuActive and KH2Sora.CMenuActive() and not KH2Sora.DriveMenuOpen() then
		-- HUD H2: KH2's command menu has the D-pad; a button held when it goes away is no fresh press here
		drvLast.up, drvLast.down, drvLast.tri, drvLast.conf, drvLast.e = true, true, true, true, true
		drvLast.swallow, drvLast.eHold = 0, false
		return 0
	end
	local held = 0
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	held = band(held, bnot(scHide))
	local CONF = Btn.roles(cvLayout:GetString()).confirm
	local wasOpen = KH2Sora.DriveMenuOpen()
	local kE = cmd:KeyDown(IN_USE)
	if wasOpen or drvLast.eHold then cmd:RemoveKey(IN_USE) end -- E that closed it stays taken until released too
	local MENU = bor(CONF, DRV_TRI, DRV_DOWN)
	if cmd:CommandNumber() == 0 then return bor(wasOpen and MENU or 0, drvLast.swallow) end
	local up, down, tri, conf = band(held, DRV_UP) ~= 0, band(held, DRV_DOWN) ~= 0, band(held, DRV_TRI) ~= 0,
		band(held, CONF) ~= 0
	local upP = (up and not drvLast.up) or band(lp, DRV_UP) ~= 0
	local downP = (down and not drvLast.down) or band(lp, DRV_DOWN) ~= 0
	local triP = (tri and not drvLast.tri) or band(lp, DRV_TRI) ~= 0
	local confP = (conf and not drvLast.conf) or band(lp, CONF) ~= 0
	local eP = kE and not drvLast.e
	drvLast.up, drvLast.down, drvLast.tri, drvLast.conf, drvLast.e = up, down, tri, conf, kE
	if upP then
		KH2Sora.DriveMenuToggle("pad")
	elseif wasOpen then
		if confP or eP then
			KH2Sora.DriveMenuConfirm()
		elseif triP then
			KH2Sora.DriveMenuClose("pad")
		elseif downP then
			KH2Sora.DriveMenuMove(1)
		end
	end
	-- a button that closed the picker (confirm / Triangle) stays taken until it is released: the held confirm press
	-- must not swing the Keyblade once the picker is gone (live g1: "ATTACK press" right after "DMENU close src=pick")
	drvLast.swallow = band(drvLast.swallow, held)
	local nowOpen = KH2Sora.DriveMenuOpen()
	drvLast.eHold = drvLast.eHold and kE
	if wasOpen and not nowOpen then drvLast.swallow, drvLast.eHold = band(MENU, held), kE end
	return bor((wasOpen or nowOpen) and MENU or 0, drvLast.swallow)
end

-- ---------------------------------------------------------------- KH2's command menu (HUD H2 task 12, cl_cmenu.lua)
-- Fresh presses of one real command -> KH2Sora.CMenuPress (core/cmenuinput.lua decides). Returns on, ran, eaten: the menu
-- takes input / a press ran Attack / a press closed the Drive page. A short live press reaches it once (lp).
local CMenuIn = include("kh2sora/core/cmenuinput.lua")
assert(CMenuIn, "kh2sora: core/cmenuinput.lua did not load")
local DP_UP, DP_DOWN, DP_LEFT, DP_RIGHT = 0x1000, 0x2000, 0x4000, 0x8000 -- Pad.BTN (the same bits on PS and Xbox)
local cmEv, cmHeld, cmLatch = {}, { pad = 0, atk = false, jump = false }, {}

local function cmenuInput(cmd, lp)
	if cmd:CommandNumber() == 0 then return KH2Sora.CMenuTakes ~= nil and KH2Sora.CMenuTakes(), false, false end
	local held = 0
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	if live then
		held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	held = band(held, bnot(scHide))
	local kA, kJ = cmd:KeyDown(IN_ATTACK), cmd:KeyDown(IN_JUMP)
	local new = bor(band(held, bnot(cmHeld.pad)), lp)
	local aP, jP = kA and not cmHeld.atk, kJ and not cmHeld.jump
	cmHeld.pad, cmHeld.atk, cmHeld.jump = held, kA, kJ
	if not (KH2Sora.CMenuTakes and KH2Sora.CMenuTakes()) then
		if KH2Sora.CMenuTakeAttack then KH2Sora.CMenuTakeAttack() end -- a bound confirm's attack is not kept for later
		return false, false, false
	end
	local ran, eaten = KH2Sora.CMenuTakeAttack(), false
	cmLatch.sent = ran
	if new ~= 0 or aP or jP then
		local R = Btn.roles(cvLayout:GetString())
		local e = cmEv
		e.up, e.down, e.left, e.right = band(new, DP_UP) ~= 0, band(new, DP_DOWN) ~= 0, band(new, DP_LEFT) ~= 0,
			band(new, DP_RIGHT) ~= 0
		e.confirm, e.cancel = band(new, R.confirm) ~= 0, band(new, R.cancel) ~= 0
		e.attack_key, e.jump_key = aP, jP
		if e.up or e.down or e.left or e.right or e.confirm or e.cancel or aP or jP then
			local out = KH2Sora.CMenuPress(e, new ~= 0 and (live and "live" or "pad") or "key")
			ran, eaten = ran or out.attack, out.jump_eaten
		end
	end
	return true, ran, eaten
end

-- what the menu lets through (core/cmenuinput.lua); scratch commands only follow it. With the menu off everything passes,
-- except a button whose press the menu kept: not until it is released (a greyed row's confirm must not fire the gun)
local function cmenuFilter(cmd, on, ran, eaten, atk, jump)
	local real = cmd:CommandNumber() ~= 0
	local down = atk or cmd:KeyDown(IN_ATTACK)
	if not on then
		local pass = down and not cmLatch.block
		if real then pass = CMenuIn.off_attack(cmLatch, down) end
		if down and not pass then
			atk = false
			cmd:RemoveKey(IN_ATTACK)
		end
		if real then return atk, CMenuIn.hold_jump(cmLatch, jump, false) end
		return atk, jump and not cmLatch.jump
	end
	if real then
		local held, gap = CMenuIn.hold_confirm(cmLatch, cmLatch.sent, ran)
		atk = CMenuIn.hold_attack(cmLatch, down or held or ran, ran) and not gap
		jump = CMenuIn.hold_jump(cmLatch, jump, eaten)
	else
		atk = down and cmLatch.atk or false
		jump = jump and not cmLatch.jump
	end
	if not atk then cmd:RemoveKey(IN_ATTACK) end
	return atk, jump
end

-- on a ladder and in deep water Garry's Mod's movement has him (sh_engmove.lua), and it knows no pad: the stick goes in as its keys would, the jump button swims up. Down
-- is Square, or Ctrl under the KH2 camera, which has no look down of his (without it he dives where he looks, as everybody). The keys stay the engine's
local function engineInput(cmd, ply, lp)
	local way = KH2Sora.EngineWay and KH2Sora.EngineWay(ply)
	if not way then return end
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	local pad = not live and not cvNoPad:GetBool() and KH2Sora.Pad and KH2Sora.Pad.Read() or nil
	local held = bor(live and live.buttons or pad and pad.buttons or 0, lp)
	local x, y = 0, 0
	if live and live.stick then x, y = live.stick.x, live.stick.y elseif pad then x, y = pad.lx, pad.ly end
	local keys = cmd:GetButtons()
	if Stick.read(x, y).mag > 0 then
		local f, s = M.encode_stick(x, y)
		cmd:SetForwardMove(f)
		cmd:SetSideMove(s)
		if y ~= 0 then keys = bor(keys, y > 0 and IN_FORWARD or IN_BACK) end
		if x ~= 0 then keys = bor(keys, x > 0 and IN_MOVERIGHT or IN_MOVELEFT) end
	end
	if band(held, jumpMask()) ~= 0 then keys = bor(keys, IN_JUMP) end
	if way == "water" then
		local duck = band(keys, IN_DUCK) ~= 0 and KH2Sora.CameraActive and KH2Sora.CameraActive()
		if duck then keys = band(keys, bnot(IN_DUCK)) end
		if duck or band(held, rollMask()) ~= 0 then cmd:SetUpMove(-M.STICK_SCALE) end
	end
	cmd:SetButtons(keys)
end

-- Without our module Garry's Mod moves by the stick too and presses the walk keys for it, from a tilt on that is no step yet in KH2: they would count as
-- the keyboard's full tilt. Its own threshold is 0.15 (joy_forwardthreshold). A key that is really down stays: a worn stick takes nothing from the keyboard
local JOY_KEYS = 0.14
local WALK = { ["+forward"] = IN_FORWARD, ["+back"] = IN_BACK, ["+moveleft"] = IN_MOVELEFT, ["+moveright"] = IN_MOVERIGHT }
local LAST_KEY = 113 -- the keyboard and the mouse; the pad begins at 114
local function stickKeys(cmd)
	local pad = KH2Sora.Pad and KH2Sora.Pad.Read()
	if not pad then return end
	local off = band(cmd:GetButtons(), bor(math.abs(pad.ly) > JOY_KEYS and bor(IN_FORWARD, IN_BACK) or 0, math.abs(pad.lx) > JOY_KEYS and bor(IN_MOVELEFT, IN_MOVERIGHT) or 0))
	if off == 0 then return end
	for c = 1, LAST_KEY do
		if input.IsButtonDown(c) then off = band(off, bnot(WALK[input.LookupKeyBinding(c) or ""] or 0)) end
	end
	if off ~= 0 then cmd:SetButtons(band(cmd:GetButtons(), bnot(off))) end
end

-- his controls are taken: what he holds down meanwhile is no new press for the menu or the Reaction slot when they come back (GUESS-light: KH2 counts a press by its edge)
local function heldOff(cmd)
	if cmd:CommandNumber() == 0 then return end
	local live, held = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput(), 0
	if live then held = live.buttons or 0
	elseif not cvNoPad:GetBool() and KH2Sora.Pad then
		local pad = KH2Sora.Pad.Read()
		held = pad and pad.buttons or 0
	end
	cmHeld.pad, cmHeld.atk, cmHeld.jump = held, cmd:KeyDown(IN_ATTACK), cmd:KeyDown(IN_JUMP)
	duelLast.e, duelLast.r, duelLast.tri, duelLast.down = cmd:KeyDown(IN_USE), cmd:KeyDown(IN_RELOAD), band(held, DUEL_TRI) ~= 0, band(held, DUEL_DOWN) ~= 0
end

hook.Add("CreateMove", "kh2sora_input", function(cmd)
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then
		lastSrc = nil
		if KH2Sora.CMenuTakeAttack then KH2Sora.CMenuTakeAttack() end
		pickDrop()
		if KH2Sora.TakeLivePress then KH2Sora.TakeLivePress() end -- no stale press for later
		return
	end
	-- live presses: taken once, into a real command (CreateMove also runs every frame with a scratch command 0)
	local lp = 0
	if cmd:CommandNumber() ~= 0 and KH2Sora.TakeLivePress then lp = KH2Sora.TakeLivePress() end
	introInput(cmd, ply, lp)
	if KH2Sora.BossIntroHolds and KH2Sora.BossIntroHolds() or KH2Sora.BossNoControl and KH2Sora.BossNoControl() then -- KH2's start scene: an idle command (a press that skips it, just above, is not held any more); or his script has the controls
		castIdle(); heldOff(cmd); Limit.react_off(reactL)
		hudTap.keys = nil -- (what goes down now is no press later)
		cmd:ClearMovement(); cmd:ClearButtons(); cmd:SetImpulse(0)
		return
	end
	hudInput(cmd, lp)
	if KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then -- HUD H4: the ability screen is open: an idle command
		castIdle(); Limit.react_off(reactL)
		cmd:ClearMovement()
		cmd:ClearButtons()
		return
	end
	if KH2Sora.ItemsMenuInput and KH2Sora.ItemsMenuInput(cmd, lp) then Limit.react_off(reactL); return castIdle() end -- items task 5: the slot editor is open: an empty command
	castInput(ply, lp, cmd:CommandNumber() ~= 0) -- magic task 9: L1 + a face button, first
	reactInput(cmd, ply, scHide ~= 0 and band(lp, bnot(scHide)) or lp) -- limit task 10: the follow-up button
	if scHide ~= 0 then lp = band(lp, bnot(scHide)) end
	duelInput(cmd, ply, lp) -- the reaction slot (duel plan task 4); also in noclip / ladder / water / vehicle
	local drvStrip = driveInput(cmd, lp) -- drive task 10: the Drive picker (0 with the feature off)
	if drvStrip ~= 0 then lp = band(lp, bnot(drvStrip)) end
	local cmOn, cmRan, cmEaten = cmenuInput(cmd, lp) -- HUD H2: KH2's command menu (cmOn false: exactly main)
	-- noclip, ladder, water, vehicle, dead: the engine moves him with its own forward / side (sh_move.lua)
	if KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply) then
		if cmd:CommandNumber() ~= 0 then pickDrop() end
		cmenuFilter(cmd, false, false, false, false, false)
		engineInput(cmd, ply, lp)
		return
	end
	if cmd:CommandNumber() ~= 0 then sendPick(cmd) end
	if KH2Sora.EnginePad and KH2Sora.EnginePad() then stickKeys(cmd) end
	local x, y, jump, src, roll
	local JUMP, ROLL = jumpMask(), rollMask()
	local ATK = attackMask()
	local atk, r1, r2held, rx = false, false, false, 0
	local l1, l2held = false, false -- weapons task 8 (W5): secondary / reload of another weapon
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	local pad, raw = nil, cmd:GetButtons() -- raw = the keys / mouse as the engine read them
	if scHide ~= 0 then -- magic task 9: a shortcut's button is no jump / roll / attack
		JUMP, ROLL, ATK = band(JUMP, bnot(scHide)), band(ROLL, bnot(scHide)), band(ATK, bnot(scHide))
	end
	if drvStrip ~= 0 then ATK = band(ATK, bnot(drvStrip)) end -- the picker has the confirm button (drive task 10)
	if live then
		atk = band(live.buttons or 0, ATK) ~= 0
		r1 = band(live.buttons or 0, Btn.R1) ~= 0
		r2held = band(live.buttons or 0, LIVE_R2) ~= 0
		l1 = band(live.buttons or 0, PAD_L1) ~= 0
		l2held = band(live.buttons or 0, LIVE_L2) ~= 0
		rx = cvTestRx:GetFloat()
		src = "live"
		x, y = 0, 0
		if live.stick then x, y = live.stick.x, live.stick.y end
		jump = band(live.buttons or 0, JUMP) ~= 0
		roll = band(live.buttons or 0, ROLL) ~= 0
	else
		local kx, ky = M.keyboard_stick(cmd:KeyDown(IN_FORWARD), cmd:KeyDown(IN_BACK), cmd:KeyDown(IN_MOVELEFT),
			cmd:KeyDown(IN_MOVERIGHT), cmd:KeyDown(IN_WALK))
		jump = cmd:KeyDown(IN_JUMP)
		roll = cmd:KeyDown(IN_SPEED) -- keyboard roll key = +speed (Shift; GUESS, project decision); +walk stays the walk key
		if not cvNoPad:GetBool() and KH2Sora.Pad then pad = KH2Sora.Pad.Read() end
		x, y = kx, ky
		if pad then
			src = "pad"
			jump = jump or band(pad.buttons or 0, JUMP) ~= 0
			roll = roll or band(pad.buttons or 0, ROLL) ~= 0
			atk = band(pad.buttons or 0, ATK) ~= 0
			r1 = band(pad.buttons or 0, Btn.R1) ~= 0
			r2held = (pad.r2 or 0) >= R2_HELD
			l1 = band(pad.buttons or 0, PAD_L1) ~= 0
			l2held = (pad.l2 or 0) >= R2_HELD
			rx = pad.rx or 0
			if Stick.read(pad.lx, pad.ly).mag > 0 then x, y = pad.lx, pad.ly end
		else
			src = "keyboard"
		end
	end
	-- CreateMove also runs every frame with a scratch command (CommandNumber 0, never sent): take the press only into a
	-- real one
	local keyblade = KH2Sora.HasKeyblade and KH2Sora.HasKeyblade(ply)
	-- weapons task 10 (W7): another weapon that can lock (kh2sora_feature_weapons 1, kh2sora_feature_lockon 1)
	local gunLock = not keyblade and cvLockon ~= nil and cvLockon:GetBool() and KH2Sora.LockWeapon ~= nil
		and KH2Sora.LockWeapon(ply)
	local m3 = input.IsMouseDown(MOUSE_MIDDLE) and not vgui.CursorVisible()
	if cmd:CommandNumber() ~= 0 then
		if band(lp, JUMP) ~= 0 then jump = true end
		if band(lp, ROLL) ~= 0 then roll = true end
		if band(lp, ATK) ~= 0 then atk = true end
		if (keyblade or gunLock) and band(lp, Btn.R1) ~= 0 and not r1 then pend.lock = true end -- a short live R1 tap
		if (keyblade or gunLock) and band(lp, 0xC0000) ~= 0 then pend.sw = band(lp, 0x40000) ~= 0 and 1 or -1 end -- TEST ONLY (kh2sora_dbg_mash flick)
	end
	atk, jump = cmenuFilter(cmd, cmOn, cmRan, cmEaten, atk, jump)
	-- attack / lock-on (phase 3 task 8): only with the Keyblade out
	if keyblade then
		if r1 and not lastR1 then pend.lock = true end
		local locked = ply.GetLockTarget ~= nil and IsValid(ply:GetLockTarget()) or false
		local fd = Btn.flick(lockFlick, r2held and rx or 0, FLICK_ON, FLICK_OFF)
		if fd ~= 0 then pend.sw = fd end
		local me = Btn.mouse_lock(lockMouse, cmd:KeyDown(IN_ATTACK2), cmd:GetMouseX() + cvTestMx:GetInt(), locked, MOUSE_FLICK_ON,
			MOUSE_FLICK_OFF)
		if me == "toggle" then pend.lock = true elseif me then pend.sw = me end
		if rides(ply) then pend.lock, pend.sw = false, 0 end
		local b = band(cmd:GetButtons(), bnot(IN_ATTACK2))
		if atk then b = bor(b, IN_ATTACK) end
		cmd:SetButtons(lockButtons(cmd, b))
	else
		lockMouse = {}
		if gunLock then
			-- weapons task 10: the lock toggle = the pad's / a live R1 press or mouse 3, switch = R2 + flick (as the
			-- Keyblade's); IN_ATTACK2 / mouse 2 stay the weapon's secondary, so no mouse-2 lock or sweep
			if r1 and not lastR1 then pend.lock = true end
			if m3 and not lastM3 then pend.lock = true end
			local fd = Btn.flick(lockFlick, r2held and rx or 0, FLICK_ON, FLICK_OFF)
			if fd ~= 0 then pend.sw = fd end
		else
			pend.lock, pend.sw = false, 0
			lockFlick = {}
		end
		-- weapons task 8 (W5): another weapon with the feature on gets the pad / live attack, secondary and reload roles
		local gest = KH2Sora.GestureOf ~= nil and KH2Sora.GestureOf(ply) ~= nil -- (WeaponKind is nil then, and his attack has to end it: sh_gesture.lua GestureLatch)
		if KH2Sora.WeaponKind and KH2Sora.WeaponKind(ply) ~= nil or gest and KH2Sora.WeaponsOn() then
			local b = cmd:GetButtons()
			-- our notes (crowbar): a combo melee weapon gets the press as IN_BULLRUSH here too (sh_weapons.lua's remap),
			-- so the command never carries IN_ATTACK whatever order the client runs StartCommand / CreateMove in; with
			-- IN_ATTACK the client predicted the weapon's own PrimaryAttack each command (the server, remapped, never
			-- swung it) and its swing sound restarted every tick while the press was held
			if atk then b = bor(b, KH2Sora.MeleeCombo and KH2Sora.MeleeCombo(ply) and IN_BULLRUSH or IN_ATTACK) end
			if l2held then b = bor(b, IN_ATTACK2) end
			if l1 or (cmd:CommandNumber() ~= 0 and band(lp, PAD_L1) ~= 0) then b = bor(b, IN_RELOAD) end
			if gunLock then b = lockButtons(cmd, b) end -- task 10
			cmd:SetButtons(b)
		elseif gest and atk then
			cmd:SetButtons(bor(cmd:GetButtons(), IN_BULLRUSH)) -- weapons 0: the pad fires no other weapon, so never IN_ATTACK
		end
	end
	if rides(ply) then
		pend.lock, pend.sw = false, 0
		local b = cmd:GetButtons()
		if atk or band(b, IN_ATTACK) ~= 0 then b = bor(b, IN_BULLRUSH) end
		cmd:SetButtons(band(b, bnot(bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_USE))))
	end
	lastR1 = r1
	lastM3 = m3
	if src == "live" then
		KH2Sora.InputDevice = "live"
	elseif src == "pad" and (pad.buttons ~= 0 or l2held or r2held or Stick.read(pad.lx, pad.ly).mag > 0) then
		KH2Sora.InputDevice = "pad"
	elseif src == "pad" and (pad.lx ~= 0 or pad.ly ~= 0 or pad.rx ~= 0 or pad.ry ~= 0) and KH2Sora.EnginePad and KH2Sora.EnginePad() then
		KH2Sora.InputDevice = "pad" -- (Garry's Mod's joystick puts the right stick's turn into the command as mouse movement)
	elseif raw ~= 0 or cmd:GetMouseX() ~= 0 then
		KH2Sora.InputDevice = "keyboard"
	end
	if src ~= lastSrc then
		KH2Sora.Log("INPUT src=%s", src)
		lastSrc = src
	end
	if cmd:CommandNumber() ~= 0 and (x ~= lastX or y ~= lastY or jump ~= lastJump or atk ~= lastAtk) then
		lastX, lastY, lastJump, lastAtk = x, y, jump, atk
		if cvDebugMove and cvDebugMove:GetBool() then
			KH2Sora.Log("INPUT cmd=%d st=%.2f,%.2f jump=%d atk=%d kb=%d", cmd:CommandNumber(), x, y, jump and 1 or 0,
				atk and 1 or 0, keyblade and 1 or 0)
		end
	end
	local f, s = M.encode_stick(x, y)
	cmd:SetForwardMove(f)
	cmd:SetSideMove(s)
	cmd:SetUpMove(KH2Sora.TrinitySeen and KH2Sora.TrinitySeen() or 0) -- (nothing else reads it: sh_trinity.lua)
	if jump then
		cmd:SetButtons(bor(cmd:GetButtons(), IN_JUMP))
	else
		cmd:SetButtons(band(cmd:GetButtons(), bnot(IN_JUMP)))
	end
	-- the roll rides in IN_SPEED (sh_move.lua reads its press; the engine's own sprint is unused while Sora moves)
	if roll then
		cmd:SetButtons(bor(cmd:GetButtons(), IN_SPEED))
	else
		cmd:SetButtons(band(cmd:GetButtons(), bnot(IN_SPEED)))
	end
end)

-- ---------------------------------------------------------------- GMod's joystick layer (warn only)
do
	local c, f = GetConVar("joystick"), GetConVar("joystick_force_disabled")
	KH2Sora.Log("JOY joystick=%s joystick_force_disabled=%s", c and c:GetString() or "?", f and f:GetString() or "?")
end

local nextJoy = 0
hook.Add("Think", "kh2sora_joystick", function()
	if KH2Sora.JoyWarned or RealTime() < nextJoy then return end
	nextJoy = RealTime() + 1
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then return end
	local c = GetConVar("joystick")
	if not c or c:GetString() == "0" then return end
	if KH2Sora.Pad and KH2Sora.Pad.Loaded == false then return end -- no module: that layer is what reads the pad for us (cl_pad.lua)
	KH2Sora.JoyWarned = true -- once per session (kept in KH2Sora across a Lua refresh)
	KH2Sora.Log("JOY warning: joystick=%s while Sora (set joystick 0)", c:GetString())
	local line = "GMod's joystick layer is on and reads your controller too. Type  joystick 0  in the console to turn it off."
	KH2Sora.OwnLine(line)
end)
