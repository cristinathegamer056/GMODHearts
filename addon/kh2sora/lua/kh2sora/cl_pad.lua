-- Game controller input through the native module kh2pad (garrysmod/lua/bin/gmcl_kh2pad_win64.dll, SDL2).
--   KH2Sora.Pad.Read() -> { lx, ly, rx, ry, l2, r2, buttons } or nil (module missing or no pad connected)
--     sticks -1..1 with up/forward = +1 (ly, ry), triggers 0..1, buttons = bitmask KH2Sora.Pad.BTN
--   kh2sora_debug_nopad 1 (cl_input.lua): the pad counts as absent for every reader (Read and PadName give nil): a real
--     pad on the PC reaches every running copy, focused or not
--   kh2sora_debug_pad 1: logs "kh2sora: PAD ..." every 30 frames; "kh2sora: PAD none" once when the module
--   or the pad is missing (again after a pad was seen and then lost).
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

local readFrame, readVal = -1, nil
function Pad.Read()
	return Gate.pad(KH2Sora.PadGate, Pad.ReadRaw())
end
function Pad.ReadRaw()
	if not Pad.Loaded then return nil end
	local f = FrameNumber()
	if f == readFrame then return readVal end
	readFrame = f
	local lx, ly, rx, ry, l2, r2, buttons = kh2pad.Poll()
	if noPad() or not kh2pad.Connected() then readVal = nil; return nil end
	if system and not system.HasFocus() then -- the pad plays the window in front only (two windows on one PC; a game left with Alt + Tab)
		lx, ly, rx, ry, l2, r2, buttons = 0, 0, 0, 0, 0, 0, 0
	end
	readVal = { lx = lx, ly = ly, rx = rx, ry = ry, l2 = l2, r2 = r2, buttons = buttons }
	return readVal
end

-- the connected pad's SDL name (the HUD's button glyphs, core/glyph.lua), nil without one
function KH2Sora.PadName()
	return Pad.Loaded and not noPad() and kh2pad.Connected() and kh2pad.Name() or nil
end

local frame = 0
local saidNone = false
local lastName = nil
hook.Add("Think", "kh2sora_pad_debug", function()
	if not debugPad:GetBool() then return end
	frame = frame + 1
	if frame % 30 ~= 0 then return end
	local s = Pad.Read()
	if not s then
		if not saidNone then
			KH2Sora.Log("PAD none")
			saidNone = true
			lastName = nil
		end
		return
	end
	saidNone = false
	local name = kh2pad.Name()
	if name ~= lastName then
		KH2Sora.Log("PAD connected: %s", name)
		lastName = name
	end
	KH2Sora.Log("PAD lx=%.3f ly=%.3f rx=%.3f ry=%.3f btn=%x", s.lx, s.ly, s.rx, s.ry, s.buttons)
end)
