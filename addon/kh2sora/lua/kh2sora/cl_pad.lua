-- Game controller input through the native module kh2pad (garrysmod/lua/bin/gmcl_kh2pad_win64.dll, SDL2).
--   KH2Sora.Pad.Read() -> { lx, ly, rx, ry, l2, r2, buttons } or nil (module missing or no pad connected)
--     sticks -1..1 with up/forward = +1 (ly, ry), triggers 0..1, buttons = bitmask KH2Sora.Pad.BTN
--   kh2sora_debug_nopad 1 (cl_input.lua): the pad counts as absent for every reader (Read and PadName give nil): a real
--     pad on the PC reaches every running copy, focused or not
--   kh2sora_debug_pad 1: logs "kh2sora: PAD ..." every 30 frames; "kh2sora: PAD none" once when the module
--   or the pad is missing (again after a pad was seen and then lost).
-- Without the module (it is a Windows file: Steam Deck, Linux) the pad comes from Garry's Mod itself, core/enginepad.lua: the same table, so every
--   reader works. Nothing is saved: no ConVar, no bind. While he is Sora (not in a vehicle) Garry's Mod's own binds of the pad's buttons are held
--   back one by one as they are pressed (PlayerBindPress), so there is nothing to put back afterwards, not even after a crash. START is always Garry's
--   Mod's menu (the engine takes it, bound or not), so KH2's OPTIONS is L1 held + View here: the settings,
--   and from there the abilities. kh2sora_debug_nopad 1 = all that off.
--   KH2Sora.EnginePad() = this way is in use     PadBind(code) = this bind is held back (our other PlayerBindPress hooks ask it first)
--   PadKey(code) = a pad button that reached a panel as a key     EnginePadTurns() = the engine's joystick turns the view too (cl_camera.lua)
--   KH2Sora.LAYOUT_CVAR = the ConVar of the face buttons in use. Here it is one of its own, kh2sora_layout_gmod, with West (A attacks) as its default (user
--     2026-12-25): Garry's Mod saves kh2sora_layout's default "jp" as well, so nobody can tell from it whether a player has chosen. Only the player writes either
--   Not known: an unnamed pad on Linux pulled out with a stick held (the game may keep its last values; joy_xcontroller_found never said it was there)
--   Logs: "PAD way=..." at load, "PAD found" / "PAD lost"; with kh2sora_debug_pad 1 also "PAD raw ..." = what the game gives (the line for a player to send).
KH2Sora = KH2Sora or {}
local Pad = {}
KH2Sora.Pad = Pad

-- Bits, in the order of docs/KH2_CONTROLLER_REFERENCE.md (Cross, Circle, Square, Triangle first).
-- Must match native/kh2pad/kh2pad_core.h.
Pad.BTN = {
	CROSS    = 0x0001,
	CIRCLE   = 0x0002,
	SQUARE   = 0x0004,
	TRIANGLE = 0x0008,
	L1       = 0x0010,
	R1       = 0x0020,
	L3       = 0x0040,
	R3       = 0x0080,
	OPTIONS  = 0x0100,
	CREATE   = 0x0200,
	PS       = 0x0400,
	TOUCHPAD = 0x0800,
	UP       = 0x1000,
	DOWN     = 0x2000,
	LEFT     = 0x4000,
	RIGHT    = 0x8000,
}

local debugPad = CreateClientConVar("kh2sora_debug_pad", "0", false, false,
	"1 = log the controller state every 30 frames (kh2sora: PAD ...)", 0, 1)

-- A Lua ConVar does not exist yet when the launch line runs, so "+kh2sora_debug_pad 1" is dropped by the engine
-- ("Unknown command", seen in Task 4). Turn it on with the live file: tools\Send-Live.ps1 -N n 'set kh2sora_debug_pad 1'
-- (Task 11; the old debug_pad.txt seed file is gone).

-- Load the module once. A missing module or a load error leaves Pad.Loaded false; nothing else breaks.
Pad.Loaded = false
if util.IsBinaryModuleInstalled and util.IsBinaryModuleInstalled("kh2pad") then
	local ok, err = pcall(require, "kh2pad")
	if ok and kh2pad and kh2pad.Poll then
		Pad.Loaded = true
		local e = kh2pad.Error and kh2pad.Error() or ""
		KH2Sora.Log("kh2pad loaded (%s)%s", tostring(kh2pad.Version), e ~= "" and (" init error: " .. e) or "")
	else
		KH2Sora.Log("kh2pad failed to load: %s", tostring(err))
	end
else
	KH2Sora.Log("kh2pad module not installed (lua/bin/gmcl_kh2pad_win64.dll)")
end

local cvNoPad = nil -- made by cl_input.lua, which loads later
local function noPad()
	cvNoPad = cvNoPad or GetConVar("kh2sora_debug_nopad")
	return cvNoPad ~= nil and cvNoPad:GetBool()
end

-- One poll per rendered frame (cl_input, cl_camera and the debug log all read it): the same table for the frame.
-- Callers must not change it.
-- HUD H4: KH2Sora.PadGate (core/padgate.lua): while the ability screen is open Pad.Read() is an idle pad; the screen itself
-- reads Pad.ReadRaw().
local Gate = include("kh2sora/core/padgate.lua")
assert(Gate, "kh2sora: core/padgate.lua did not load")
KH2Sora.PadGate = Gate.new()

local EP = include("kh2sora/core/enginepad.lua")
assert(EP, "kh2sora: core/enginepad.lua did not load")
local ENGINE = not Pad.Loaded and input ~= nil and input.GetAnalogValue ~= nil and input.IsButtonDown ~= nil
local LINUX = system ~= nil and system.IsLinux ~= nil and system.IsLinux()
local ep = EP.new()
local cvJoy, cvFound
local function joy() cvJoy = cvJoy or GetConVar("joystick"); return cvJoy and cvJoy:GetString() or "?" end
local function trusted()
	if not ENGINE then return false, "Garry's Mod cannot read one" end
	cvFound = cvFound or GetConVar("joy_xcontroller_found") -- the engine sets it when an Xbox-type pad is there
	return EP.trust(ep, cvFound and cvFound:GetString() or nil, LINUX)
end
KH2Sora.Log("PAD way=%s os=%s arch=%s joystick=%s", Pad.Loaded and "module" or ENGINE and "engine" or "none", LINUX and "linux" or "windows", jit and jit.arch or "?", joy())

KH2Sora.LAYOUT_CVAR = "kh2sora_layout"
if ENGINE then
	KH2Sora.LAYOUT_CVAR = "kh2sora_layout_gmod"
	CreateClientConVar(KH2Sora.LAYOUT_CVAR, "west", true, false, "KH2 face buttons without our controller module (Steam Deck, Linux): west = A attacks, B jumps (default); jp = the other way round")
end

function KH2Sora.EnginePad() return ENGINE and not noPad() and (trusted()) end
function KH2Sora.PadKey(code) return EP.is_pad(code) and KH2Sora.EnginePad() end
function KH2Sora.PadBind(code)
	if not EP.takes(code) or not KH2Sora.EnginePad() then return false end
	local ply = LocalPlayer()
	return IsValid(ply) and KH2Sora.IsSora ~= nil and KH2Sora.IsSora(ply) and not ply:InVehicle()
end
function KH2Sora.EnginePadTurns()
	if not KH2Sora.EnginePad() or joy() == "0" then return false end
	local s = EP.sample(input.GetAnalogValue, input.IsButtonDown, LINUX, EP.flat_now(ep, LINUX))
	return s.rx ~= 0 or s.ry ~= 0
end
if ENGINE then
	hook.Add("PlayerBindPress", "kh2sora_pad", function(_, _, _, code)
		if KH2Sora.PadBind(code) then return true end
	end)
end
if ENGINE and LINUX then
	-- once told "joystick 0" (our own advice, for the module): there a pad may stay dumb. On Windows it comes in all the same (seen live, 2026-12-26)
	local nextLook = 0
	hook.Add("Think", "kh2sora_pad_off", function()
		if KH2Sora.JoyOffSaid or ep.seen or RealTime() < nextLook then return end
		nextLook = RealTime() + 1
		local ply = LocalPlayer()
		if joy() ~= "0" or noPad() or not (trusted()) or not cvFound or cvFound:GetString() ~= "1" or not IsValid(ply) or not KH2Sora.IsSora(ply) then return end
		KH2Sora.JoyOffSaid = true
		KH2Sora.OwnLine("If your controller does nothing, type  joystick 1  in the console.")
	end)
end

local wantSettings = false -- L1 + View was pressed: for the Think below (a reading may be asked for while a picture is drawn)
local function engineRead()
	if noPad() then return nil end
	local ok, why, unsure = trusted()
	if not ok then
		if ep.seen then KH2Sora.Log("PAD lost: %s", why) end
		EP.lost(ep)
		return nil
	end
	local seen = ep.seen
	local s, settings = EP.step(ep, EP.sample(input.GetAnalogValue, input.IsButtonDown, LINUX, EP.flat(ep, input.GetAnalogValue, input.IsButtonDown, LINUX)), not system.HasFocus() or gui.IsGameUIVisible(), unsure)
	wantSettings = wantSettings or settings == true
	if ep.seen and not seen then KH2Sora.Log("PAD found: read through Garry's Mod (%s), joystick=%s", why, joy()) end
	return s
end

local readFrame, readVal = -1, nil
function Pad.Read()
	return Gate.pad(KH2Sora.PadGate, Pad.ReadRaw())
end
function Pad.ReadRaw()
	if not (Pad.Loaded or ENGINE) then return nil end
	local f = FrameNumber()
	if f == readFrame then return readVal end
	readFrame = f
	if ENGINE then readVal = engineRead(); return readVal end
	local lx, ly, rx, ry, l2, r2, buttons = kh2pad.Poll()
	if noPad() or not kh2pad.Connected() then readVal = nil; return nil end
	if system and not system.HasFocus() then -- the pad plays the window in front only (two windows on one PC; a game left with Alt + Tab)
		lx, ly, rx, ry, l2, r2, buttons = 0, 0, 0, 0, 0, 0, 0
	end
	readVal = { lx = lx, ly = ly, rx = rx, ry = ry, l2 = l2, r2 = r2, buttons = buttons }
	return readVal
end

if ENGINE then
	KH2Sora.PAD_SETTINGS = "hold L1 and press View" -- for the texts that name the button of the settings
	local TOLD = "kh2sora/pad_told.txt"
	local told
	hook.Add("Think", "kh2sora_pad_settings", function()
		Pad.ReadRaw()
		local want = wantSettings
		wantSettings = false
		local ply = LocalPlayer()
		if not ep.seen or not IsValid(ply) or not KH2Sora.IsSora(ply) or ply:InVehicle() then return end
		if want and KH2Sora.SetMenuPad then KH2Sora.SetMenuPad() end
		if told == nil then told = file.Read(TOLD, "DATA") ~= nil end
		if told then return end
		told = true
		file.CreateDir("kh2sora")
		file.Write(TOLD, "1")
		KH2Sora.OwnLine("On your controller: hold L1 (LB) and press View for the GMODHearts settings. Your abilities are in there too.")
	end)
end

-- the connected pad's SDL name (the HUD's button glyphs, core/glyph.lua), nil without one
function KH2Sora.PadName()
	if ENGINE then return ep.seen and KH2Sora.EnginePad() and "Xbox-type pad (Garry's Mod)" or nil end -- (its name is not to be had)
	return Pad.Loaded and not noPad() and kh2pad.Connected() and kh2pad.Name() or nil
end

local frame = 0
local saidNone = false
local lastName = nil
local lastDown = nil
local hinted = false
hook.Add("Think", "kh2sora_pad_debug", function()
	if not debugPad:GetBool() then return end
	frame = frame + 1
	local tap = false
	if ENGINE then -- a button's press and release at once
		local d = EP.raw_line(function() end, input.IsButtonDown, input.GetKeyName, input.LookupKeyBinding)
		tap, lastDown = d ~= lastDown, d
		-- a player who has a pad in his hands: Steam turns it into keys (its "Keyboard and Mouse" layouts), and then no pad ever reaches the game
		if not hinted and not ep.had and not ep.seen then
			for c = 1, 113 do
				if input.IsButtonDown(c) then
					hinted = true
					KH2Sora.Log("PAD hint: keys or the mouse come in, but no controller. If you press them on a controller (Steam Deck), Steam sends them: choose a Gamepad layout for Garry's Mod in Steam's controller settings")
					break
				end
			end
		end
	end
	if frame % 30 ~= 0 and not tap then return end
	local s = Pad.Read()
	if ENGINE then
		local ok, why = trusted()
		local ply = LocalPlayer()
		KH2Sora.Log("PAD raw way=engine os=%s joystick=%s found=%s use=%d (%s) sora=%d menu=%d %s", LINUX and "linux" or "windows", joy(), cvFound and cvFound:GetString() or "?",
			ok and not noPad() and 1 or 0, why, IsValid(ply) and KH2Sora.IsSora and KH2Sora.IsSora(ply) and 1 or 0, gui.IsGameUIVisible() and 1 or 0,
			EP.raw_line(input.GetAnalogValue, input.IsButtonDown, input.GetKeyName, input.LookupKeyBinding))
	end
	if not s then
		if not saidNone then
			KH2Sora.Log("PAD none")
			saidNone = true
			lastName = nil
		end
		return
	end
	saidNone = false
	local name = KH2Sora.PadName()
	if name ~= lastName then
		KH2Sora.Log("PAD connected: %s", name)
		lastName = name
	end
	KH2Sora.Log("PAD lx=%.3f ly=%.3f rx=%.3f ry=%.3f btn=%x", s.lx, s.ly, s.rx, s.ry, s.buttons)
end)
