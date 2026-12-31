-- our notes (crowbar part): sh_weapons.lua's StartCommand remap + cl_input.lua's CreateMove under small GMod stubs
-- (no game). With a combo melee weapon out (crowbar) the client's command must never carry IN_ATTACK, whatever order
-- the client runs the two hooks in. It did: cl_input re-added IN_ATTACK for the pad / live attack role after the
-- client's StartCommand had moved it (the server logged "WPN remap" once per live press = the sent command still had
-- IN_ATTACK), so the client predicted the crowbar's own PrimaryAttack on every new command while the server (remapped)
-- never swung it: the crowbar's WeaponSound restarted every tick while the press was held (sound_mp.live P3 host log,
-- 10-11 iceaxe_swing1.wav starts at src 1 = the owner, per 10-tick press).
local check = require("lib.check")

-- ---------------------------------------------------------------- stubs
_G.IN_ATTACK, _G.IN_JUMP, _G.IN_FORWARD, _G.IN_BACK, _G.IN_USE = 0x1, 0x2, 0x8, 0x10, 0x20
_G.IN_MOVELEFT, _G.IN_MOVERIGHT, _G.IN_ATTACK2, _G.IN_RELOAD = 0x200, 0x400, 0x800, 0x2000
_G.IN_ALT1, _G.IN_SPEED, _G.IN_WALK, _G.IN_DUCK = 0x4000, 0x20000, 0x40000, 0x4
_G.IN_WEAPON1, _G.IN_WEAPON2, _G.IN_BULLRUSH = 0x100000, 0x200000, 0x400000
_G.MOUSE_MIDDLE, _G.MOUSE_RIGHT = 109, 108
_G.bit = require("bit")

local cvars = { kh2sora_feature_weapons = 1, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 0,
	kh2sora_debug_weapons = 1, kh2sora_layout = "jp" }
local function cv(n, def)
	if cvars[n] == nil and def ~= nil then cvars[n] = tonumber(def) or def end
	return {
		GetBool = function() local v = cvars[n]; return v ~= nil and v ~= 0 and v ~= "0" end,
		GetFloat = function() return tonumber(cvars[n]) or 0 end,
		GetInt = function() return tonumber(cvars[n]) or 0 end,
		GetString = function() return tostring(cvars[n] or "") end,
	}
end
local hooks = {}
local logs = {}
_G.GetConVar = function(n) return cv(n) end
_G.CreateClientConVar = function(n, def) return cv(n, def) end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and e.valid ~= false end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.GetGlobalBool = function() return true end -- the server has gen/combat.lua
_G.CurTime = function() return 0 end
_G.RealTime = function() return 0 end
_G.input = { IsMouseDown = function() return false end }
_G.vgui = { CursorVisible = function() return false end }
_G.SERVER, _G.CLIENT = false, true

local crowbar = { valid = true, class = "weapon_crowbar" }
function crowbar:GetClass() return self.class end
function crowbar:GetHoldType() return "melee" end
function crowbar:IsScripted() return false end

local ply = { valid = true, sora = true }
function ply:GetActiveWeapon() return crowbar end
function ply:EntIndex() return 1 end

local live = nil -- the live input (cl_live.lua): { buttons = } while a live press is held
_G.LocalPlayer = function() return ply end
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	IsSora = function(e) return e.sora == true end,
	EngineMoves = function() return false end,
	HasKeyblade = function() return false end,
	GetLiveInput = function() return live end,
	TakeLivePress = function() return 0 end,
	CombatData = true,
}

dofile("addon/kh2sora/lua/kh2sora/sh_weapons.lua")
dofile("addon/kh2sora/lua/kh2sora/cl_input.lua")
local startCommand = hooks["StartCommand/kh2sora_weapons_remap"]
local createMove = hooks["CreateMove/kh2sora_input"]
assert(startCommand and createMove, "hooks missing")

local function newCmd(buttons, n)
	local c = { b = buttons or 0, n = n or 1 }
	function c:GetButtons() return self.b end
	function c:SetButtons(b) self.b = b end
	function c:KeyDown(k) return bit.band(self.b, k) ~= 0 end
	function c:RemoveKey(k) self.b = bit.band(self.b, bit.bnot(k)) end
	function c:CommandNumber() return self.n end
	function c:GetImpulse() return 0 end
	function c:GetMouseX() return 0 end
	function c:SetForwardMove() end
	function c:SetSideMove() end
	function c:SetUpMove() end
	return c
end

-- the client builds one command: the two hooks in the given order
local function clientCmd(order, engineButtons)
	local c = newCmd(engineButtons)
	if order == "sc_first" then
		startCommand(ply, c)
		createMove(c)
	else
		createMove(c)
		startCommand(ply, c)
	end
	return c
end

local CIRCLE = 0x0002 -- jp layout attack role (core/buttons.lua)

for _, order in ipairs({ "sc_first", "cm_first" }) do
	check.run("crowbar + live CIRCLE (" .. order .. "): the client's command has IN_BULLRUSH, no IN_ATTACK", function()
		live = { buttons = CIRCLE }
		local c = clientCmd(order, 0)
		live = nil
		check.eq(bit.band(c.b, IN_ATTACK), 0, "no IN_ATTACK (the crowbar's own PrimaryAttack is not predicted)")
		check.eq(bit.band(c.b, IN_BULLRUSH), IN_BULLRUSH, "the combo press rides in IN_BULLRUSH")
	end)
	check.run("crowbar + mouse 1 (" .. order .. "): no IN_ATTACK either", function()
		local c = clientCmd(order, IN_ATTACK)
		check.eq(bit.band(c.b, IN_ATTACK), 0, "no IN_ATTACK")
		check.eq(bit.band(c.b, IN_BULLRUSH), IN_BULLRUSH, "IN_BULLRUSH")
	end)
end

check.run("the server still logs one WPN remap per press and keeps IN_BULLRUSH", function()
	logs = {}
	live = { buttons = CIRCLE }
	local sent = {}
	for i = 1, 10 do sent[i] = clientCmd("sc_first", 0) end -- a 10-tick press, built on the client
	live = nil
	-- the server receives them (its own player state: the client's hook state is not the server's)
	SERVER, CLIENT = true, false
	ply.kh2sora_remap_down = nil
	for _, c in ipairs(sent) do
		startCommand(ply, c)
	end
	startCommand(ply, newCmd(0)) -- released
	SERVER, CLIENT = false, true
	for _, c in ipairs(sent) do
		check.eq(bit.band(c.b, IN_ATTACK), 0, "server: no IN_ATTACK")
		check.eq(bit.band(c.b, IN_BULLRUSH), IN_BULLRUSH, "server: IN_BULLRUSH")
	end
	local n = 0
	for _, l in ipairs(logs) do
		if l:find("^WPN remap attack%->bullrush class=weapon_crowbar ply=1") then n = n + 1 end
	end
	check.eq(n, 1, "one WPN remap line for the press")
end)

check.run("a gun: the live attack role still reaches IN_ATTACK (no remap)", function()
	crowbar.class = "weapon_pistol"
	ply.kh2sora_wk = nil
	live = { buttons = CIRCLE }
	local c = clientCmd("sc_first", 0)
	live = nil
	check.eq(bit.band(c.b, IN_ATTACK), IN_ATTACK, "IN_ATTACK")
	check.eq(bit.band(c.b, IN_BULLRUSH), 0, "no IN_BULLRUSH")
	crowbar.class = "weapon_crowbar"
	ply.kh2sora_wk = nil
end)

check.run("feature weapons 0: the crowbar keeps its own attack (mouse 1 stays IN_ATTACK)", function()
	cvars.kh2sora_feature_weapons = 0
	ply.kh2sora_wk = nil
	local c = clientCmd("sc_first", IN_ATTACK)
	check.eq(bit.band(c.b, IN_ATTACK), IN_ATTACK, "IN_ATTACK")
	check.eq(bit.band(c.b, IN_BULLRUSH), 0, "no IN_BULLRUSH")
	cvars.kh2sora_feature_weapons = 1
	ply.kh2sora_wk = nil
end)

check.run("on the skateboard no weapon in his hand hears a button: StartCommand on both sides; he has no weapon kind, and no gun camera", function()
	local ride = nil
	KH2Sora.BoardMode = function(p) return p == ply and ride or nil end
	local kind = KH2Sora.WeaponKind(ply); check.eq(kind, "melee")
	ride = "board_roll"
	check.eq(KH2Sora.WeaponKind(ply), nil); check.eq(KH2Sora.ShoulderCamOn(ply), false); check.eq(KH2Sora.ComboWeapon(ply), false); check.eq(KH2Sora.LockWeapon(ply), false)
	local start = hooks["StartCommand/kh2sora_board"]
	for _, on in ipairs({ 1, 0 }) do -- (also with Garry's Mod's weapons switched off)
		cvars.kh2sora_feature_weapons = on
		local c = newCmd(bit.bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_USE, IN_JUMP, IN_SPEED)); _G.SERVER = true; start(ply, c)
		check.eq(c.b, bit.bor(IN_BULLRUSH, IN_JUMP, IN_SPEED)); _G.SERVER = false
	end
	cvars.kh2sora_feature_weapons = 1
	local c = newCmd(bit.bor(IN_ATTACK2, IN_USE)); start(ply, c); check.eq(c.b, IN_USE, "his own PC's E is still read for the prompt (cl_input.lua takes it after that)")
	ride = nil; c = newCmd(IN_ATTACK2); start(ply, c); check.eq(c.b, IN_ATTACK2); check.eq(KH2Sora.WeaponKind(ply), "melee"); KH2Sora.BoardMode = nil
	start(ply, c); check.eq(c.b, IN_ATTACK2, "without the rules' part: as ever")
end)
