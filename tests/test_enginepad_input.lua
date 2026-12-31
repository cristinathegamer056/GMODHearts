-- The pad through Garry's Mod itself (no kh2pad module) in cl_input.lua: the engine writes its own stick turn into the command as mouse movement, and
-- "joystick 0" is the wrong advice there. Small GMod stubs, no game.
local check = require("lib.check")
_G.IN_ATTACK, _G.IN_JUMP, _G.IN_FORWARD, _G.IN_BACK, _G.IN_USE = 0x1, 0x2, 0x8, 0x10, 0x20
_G.IN_MOVELEFT, _G.IN_MOVERIGHT, _G.IN_ATTACK2, _G.IN_RELOAD = 0x200, 0x400, 0x800, 0x2000
_G.IN_ALT1, _G.IN_SPEED, _G.IN_WALK, _G.IN_DUCK = 0x4000, 0x20000, 0x40000, 0x4
_G.IN_WEAPON1, _G.IN_WEAPON2, _G.IN_BULLRUSH = 0x100000, 0x200000, 0x400000
_G.MOUSE_MIDDLE, _G.SERVER, _G.CLIENT, _G.bit = 109, false, true, require("bit")
local cvars = { kh2sora_layout = "jp", kh2sora_layout_gmod = "west", kh2sora_debug_nopad = 0, joystick = "1" }
local function cv(n, def)
	if cvars[n] == nil and def ~= nil then cvars[n] = tonumber(def) or def end
	return { GetBool = function() return (tonumber(cvars[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cvars[n]) or 0 end,
		GetInt = function() return tonumber(cvars[n]) or 0 end, GetString = function() return tostring(cvars[n] or "") end }
end
local hooks, now = {}, 0
_G.GetConVar, _G.CreateClientConVar = function(n) return cv(n) end, cv
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.RealTime = function() return now end
local keys = {} -- really pressed on the keyboard: number -> bind
_G.input = { IsMouseDown = function() return false end, IsButtonDown = function(c) return keys[c] ~= nil end, LookupKeyBinding = function(c) return keys[c] end }
_G.vgui = { CursorVisible = function() return false end }
local ply = {}
_G.LocalPlayer = function() return ply end
local pad, engine, said, logs = nil, false, 0, {}
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return true end, EngineMoves = function() return false end,
	HasKeyblade = function() return true end, OwnLine = function() said = said + 1 end, Pad = { Read = function() return pad end }, EnginePad = function() return engine end, LAYOUT_CVAR = "kh2sora_layout_gmod" }
dofile("addon/kh2sora/lua/kh2sora/cl_input.lua")
local function command(mx, buttons)
	local c = { b = buttons or 0 }
	function c:GetButtons() return self.b end
	function c:SetButtons(b) self.b = b end
	function c:KeyDown(k) return bit.band(self.b, k) ~= 0 end
	function c:RemoveKey(k) self.b = bit.band(self.b, bit.bnot(k)) end
	function c:CommandNumber() return 1 end
	function c:GetImpulse() return 0 end
	function c:GetMouseX() return mx end
	function c:SetForwardMove(v) self.f = v end
	function c:SetSideMove(v) self.s = v end
	function c:SetUpMove() end
	hooks["CreateMove/kh2sora_input"](c)
	return KH2Sora.InputDevice, c
end
local function stick(rx, ry) pad = { lx = 0, ly = 0, rx = rx, ry = ry, l2 = 0, r2 = 0, buttons = 0 } end

check.run("only the right stick moves: the pictures stay the pad's, though the engine reports it as mouse", function()
	engine = true
	stick(0, 0); pad.buttons = 1; check.eq(command(0), "pad")
	stick(0.8, 0); check.eq(command(4), "pad"); stick(0, -0.8); check.eq(command(2), "pad")
	stick(0, 0); check.eq(command(4), "keyboard", "a real mouse"); check.eq(command(0, IN_FORWARD), "keyboard")
end)
check.run("Garry's Mod presses the walk keys for a stick it moves by: a slight tilt is still KH2's standing, not a full run", function()
	engine = true
	stick(0, 0); pad.lx, pad.ly = 0.2, 0.2
	local dev, c = command(0, IN_FORWARD + IN_MOVERIGHT)
	check.eq(c.f, 0); check.eq(c.s, 0); check.eq(c.b, 0, "nor for anybody who asks for the keys"); check.eq(dev, "pad")
	keys[33] = "+forward"; dev, c = command(0, IN_FORWARD + IN_MOVERIGHT); check.eq(c.f > 0, true, "a worn stick does not take the keyboard's key"); check.eq(c.s, 0)
	keys[33] = "+back"; dev, c = command(0, IN_FORWARD + IN_BACK); check.eq(c.f < 0, true); keys[33] = nil; keys[150] = "+forward"; dev, c = command(0, IN_FORWARD); check.eq(c.f, 0, "a pad's own bind is no key"); keys[150] = nil
	pad.lx, pad.ly = 0, 0.2; dev, c = command(0, IN_MOVERIGHT); check.eq(c.s > 0, true, "a real key beside it"); check.eq(c.f, 0)
	pad.ly = 1; dev, c = command(0, IN_FORWARD); check.eq(c.f > 0, true, "the stick itself")
	stick(0, 0); dev, c = command(0, IN_FORWARD); check.eq(c.f > 0, true, "the keyboard with the pad at rest"); check.eq(c.b, IN_FORWARD)
	engine = false; stick(0, 0); pad.ly = 0.2; dev, c = command(0, IN_FORWARD); check.eq(c.f > 0, true, "with the module: as it was")
end)
check.run("Western at first: A attacks and B jumps; jp chosen: the other way round", function()
	stick(0, 0); command(0); pad.buttons = 0x1; local _, c = command(0); check.eq(c.b, IN_ATTACK, "A")
	stick(0, 0); command(0); pad.buttons = 0x2; _, c = command(0); check.eq(c.b, IN_JUMP, "B")
	cvars.kh2sora_layout_gmod = "jp"; stick(0, 0); command(0); pad.buttons = 0x1; _, c = command(0); check.eq(c.b, IN_JUMP)
	cvars.kh2sora_layout_gmod = "west"; stick(0, 0); command(0)
end)
check.run("with the module it stays as it was", function()
	engine = false
	stick(0.8, 0); check.eq(command(4), "keyboard")
end)
check.run("joystick 0 is no advice where Garry's Mod is what reads the pad; else it is given as before", function()
	engine, KH2Sora.Pad.Loaded = true, false
	for i = 1, 5 do now = i * 2; hooks["Think/kh2sora_joystick"]() end
	check.eq(said, 0); check.eq(KH2Sora.JoyWarned, nil)
	engine = false; hooks["Think/kh2sora_joystick"](); check.eq(said, 0, "no module, no pad: neither")
	KH2Sora.Pad.Loaded = true; now = 20; hooks["Think/kh2sora_joystick"](); check.eq(said, 1); now = 30; hooks["Think/kh2sora_joystick"](); check.eq(said, 1)
end)
