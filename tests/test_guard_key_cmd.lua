-- A client's Guard by its own key: +speed held (Shift; abilities_a_mp8 / mp11 drive a real client so) -> cl_input.lua's
-- CreateMove -> the command's IN_SPEED -> KeyPressed on the client and on the server -> Loco starts ONE Guard. Small GMod
-- stubs, no game. (mp8's client Guard cases never ran: the clients were dead, not the key.)
local check = require("lib.check")

_G.IN_ATTACK, _G.IN_JUMP, _G.IN_FORWARD, _G.IN_BACK, _G.IN_USE = 0x1, 0x2, 0x8, 0x10, 0x20
_G.IN_MOVELEFT, _G.IN_MOVERIGHT, _G.IN_ATTACK2, _G.IN_RELOAD = 0x200, 0x400, 0x800, 0x2000
_G.IN_ALT1, _G.IN_SPEED, _G.IN_WALK, _G.IN_DUCK = 0x4000, 0x20000, 0x40000, 0x4
_G.IN_WEAPON1, _G.IN_WEAPON2, _G.IN_BULLRUSH = 0x100000, 0x200000, 0x400000
_G.MOUSE_MIDDLE = 109
_G.bit = require("bit")
local cvars = { kh2sora_layout = "jp", kh2sora_debug_nopad = 1 }
local function cv(n, def)
	if cvars[n] == nil and def ~= nil then cvars[n] = tonumber(def) or def end
	return {
		GetBool = function() return (tonumber(cvars[n]) or 0) ~= 0 end,
		GetFloat = function() return tonumber(cvars[n]) or 0 end,
		GetInt = function() return tonumber(cvars[n]) or 0 end,
		GetString = function() return tostring(cvars[n] or "") end,
	}
end
local hooks = {}
_G.GetConVar = function(n) return cv(n) end
_G.CreateClientConVar = cv
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.RealTime = function() return 0 end
_G.input = { IsMouseDown = function() return false end }
_G.vgui = { CursorVisible = function() return false end }
_G.SERVER, _G.CLIENT = false, true
local ply = {}
_G.LocalPlayer = function() return ply end
_G.KH2Sora = { Log = function() end, IsSora = function() return true end, EngineMoves = function() return false end,
	HasKeyblade = function() return true end }
dofile("addon/kh2sora/lua/kh2sora/cl_input.lua")
local createMove = assert(hooks["CreateMove/kh2sora_input"], "hook missing")

local M = require("kh2sora.core.movemath")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")

-- one command as the engine builds it (number 0 = the scratch one of every frame)
local function command(buttons, n)
	local c = { b = buttons, f = 0, s = 0 }
	function c:GetButtons() return self.b end
	function c:SetButtons(b) self.b = b end
	function c:KeyDown(k) return bit.band(self.b, k) ~= 0 end
	function c:RemoveKey(k) self.b = bit.band(self.b, bit.bnot(k)) end
	function c:CommandNumber() return n end
	function c:GetImpulse() return 0 end
	function c:GetMouseX() return 0 end
	function c:SetForwardMove(v) self.f = v end
	function c:SetSideMove(v) self.s = v end
	function c:SetUpMove() end
	createMove(c)
	return c
end

-- the sent commands through one realm's Loco, as sh_move.lua reads them (KeyPressed = down now, up in the last command)
local function play(cmds)
	local s, last, guards = Loco.new(0), 0, 0
	for i, c in ipairs(cmds) do
		local sx, sy = M.decode_stick(c.f, c.s)
		Loco.step(s, { stick = Stick.read(sx, sy), guard_on = true,
			roll_pressed = bit.band(c.b, IN_SPEED) ~= 0 and bit.band(last, IN_SPEED) == 0 },
			{ on_ground = true, got_dz = 0, req_dz = 0 })
		last = c.b
		if s.ev.guard_start then guards = guards + 1 end
	end
	return guards, s
end

local function held(from, to, extra)
	local cmds = {}
	for i = 1, 30 do
		local b = (i >= from and i <= to) and bit.bor(IN_SPEED, extra or 0) or (extra or 0)
		command(b, 0) -- the scratch command must not eat the press
		cmds[i] = command(b, i)
	end
	return cmds
end

check.run("guard_key_one_press", function()
	for _, n in ipairs({ 1, 3, 8, 20 }) do
		local g, s = play(held(5, 4 + n))
		check.eq(g, 1, "held " .. n .. " commands: one Guard")
		check.eq(s.mode, "guard", "still the Guard")
	end
end)
check.run("guard_key_not_held", function()
	check.eq(play(held(99, 99)), 0, "no key: no Guard")
end)
check.run("guard_key_moving", function()
	check.eq(play(held(5, 12, IN_FORWARD)), 0, "with a direction held the key is the roll's, not the Guard's")
end)
