-- Live commands, client side: receives what sv_live.lua sends and tells the server when this client is in game.
--
-- HAND-OFF CONTRACT for Task 12 (cl_input.lua reads it in CreateMove; nothing else writes it):
--   KH2Sora.LiveInput = {
--     stick      = { x = -1..1, y = -1..1 } or nil   -- live `stick` (y +1 = forward, x +1 = right), nil = no override
--     buttons    = bitmask                          -- held, cl_pad.lua bits (KH2Sora.Pad.BTN) + L2 0x10000, R2 0x20000
--     pressed    = bitmask                          -- went down on the server tick of this message
--     until_tick = n                                -- valid while engine.TickCount() <= until_tick
--   }
--   KH2Sora.GetLiveInput() -> that table while valid, else nil. cl_input: when non-nil, it REPLACES the pad/keyboard
--   for this command (stick -> forward/side move, buttons -> the same IN_ mapping as the pad's bits).
--   KH2Sora.TakeLivePress() -> the buttons pressed by live messages since the last call (then cleared). A short press
--   and its "released" message can reach the client in the same frame (seen in Task 12: a 1-tick `press` never made
--   it into a command), so cl_input ORs these into the next command once.
--   The server sends a message every server tick while a live press/hold/stick runs (until_tick = now + GRACE ticks)
--   and one "released" message at the end (until_tick = -1). GRACE was 2 ticks; in single player the client's tick
--   count ran past it between messages (Task 12: a held `press` flickered off and on, which re-pressed the jump), so
--   it is 10 ticks: the "released" message ends the input anyway. Live input is a test tool: it is sent to every
--   client.
-- Logs (on change only): "kh2sora: live: input stick=%.2f,%.2f btn=0x%x" and "kh2sora: live: input released".
-- `set` lines: the server also forwards them here; a client kh2sora_* ConVar (e.g. kh2sora_debug_pad; any other name
-- is refused, core/live_policy.lua) is set on this client
-- ("kh2sora: live: set k = v (client)", only when its value still differs). Replicated ConVars are left to the server.
KH2Sora = KH2Sora or {}
local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Policy = include("kh2sora/core/live_policy.lua")
assert(Policy, "kh2sora: core/live_policy.lua did not load")

local MSG_INPUT, MSG_SET, MSG_RESET = 1, 2, 3 -- MSG_RESET: testtools, sv_live.lua `reset`
local GRACE = 10 -- client ticks; the "released" message ends the input before that

local LI = { stick = nil, buttons = 0, pressed = 0, until_tick = -1 }
KH2Sora.LiveInput = LI
local pendingPress, rawPress = 0, 0

-- HUD H4: both go through KH2Sora.PadGate (cl_pad.lua, included before): idle while the ability screen is open, which
-- itself takes KH2Sora.LiveRaw() -> the valid live input | nil, the presses since its last call
-- (collected only with kh2sora_feature_hud 1: nothing reads them otherwise)
local Gate = include("kh2sora/core/padgate.lua")
assert(Gate and KH2Sora.PadGate, "kh2sora: core/padgate.lua did not load")
local gated = { buttons = 0, pressed = 0 }

function KH2Sora.TakeLivePress()
	local p = pendingPress
	pendingPress = 0
	return Gate.press(KH2Sora.PadGate, p)
end

-- TEST ONLY (sh_debug.lua kh2sora_dbg_mash): a live press made on this client; 0x40000 / 0x80000 = a switch flick right / left
function KH2Sora.AddLivePress(mask) pendingPress = bit.bor(pendingPress, mask) end

function KH2Sora.LiveRaw()
	local p = rawPress
	rawPress = 0
	return engine.TickCount() <= LI.until_tick and LI or nil, p
end

function KH2Sora.GetLiveInput()
	if engine.TickCount() <= LI.until_tick then
		local b = Gate.held(KH2Sora.PadGate, LI.buttons or 0)
		if b == LI.buttons and not KH2Sora.PadGate.on then return LI end
		gated.stick, gated.buttons, gated.until_tick = not KH2Sora.PadGate.on and LI.stick or nil, b, LI.until_tick
		return gated
	end
	return nil
end

local lastDesc = nil

net.Receive("kh2sora_live", function()
	local kind = net.ReadUInt(4)
	if kind == MSG_INPUT then
		local active = net.ReadBool()
		if active then
			local hasStick = net.ReadBool()
			local x, y = net.ReadFloat(), net.ReadFloat()
			LI.stick = hasStick and { x = x, y = y } or nil
			LI.buttons = net.ReadUInt(32)
			LI.pressed = net.ReadUInt(32)
			pendingPress = bit.bor(pendingPress, LI.pressed)
			if (KH2Sora.AbilOn and KH2Sora.AbilOn()) or (KH2Sora.ItemsOn and KH2Sora.ItemsOn()) then rawPress = bit.bor(rawPress, LI.pressed) end
			LI.until_tick = engine.TickCount() + GRACE
			local desc = string.format("stick=%s btn=0x%x",
				hasStick and string.format("%.2f,%.2f", x, y) or "none", LI.buttons)
			if desc ~= lastDesc then
				KH2Sora.Log("live: input %s", desc)
				lastDesc = desc
			end
		else
			LI.stick, LI.buttons, LI.pressed, LI.until_tick = nil, 0, 0, -1
			if lastDesc then KH2Sora.Log("live: input released") end
			lastDesc = nil
		end
	elseif kind == MSG_SET then
		local k, v = net.ReadString(), net.ReadString()
		local okName, why = Policy.client_set_ok(k)
		if not okName then return KH2Sora.Log("live: ERROR %s", why) end
		local cv = GetConVar(k)
		-- on a listen server the client also sees the server's ConVars; only touch it when it still differs
		if cv and not cv:IsFlagSet(FCVAR_REPLICATED) and cv:GetString() ~= v then
			RunConsoleCommand(k, v)
			KH2Sora.Log("live: set %s = %s (client)", k, v)
		end
	elseif kind == MSG_RESET then
		-- testtools: the server's live `reset`: every client ConVar an earlier set / set_as touched back to its default
		local n, back = net.ReadUInt(12), 0
		for _ = 1, n do
			local k = net.ReadString()
			local cv = Policy.client_set_ok(k) and GetConVar(k)
			if cv and not cv:IsFlagSet(FCVAR_REPLICATED) and cv:GetString() ~= cv:GetDefault() then
				RunConsoleCommand(k, cv:GetDefault())
				back = back + 1
			end
		end
		LI.stick, LI.buttons, LI.pressed, LI.until_tick = nil, 0, 0, -1
		pendingPress, rawPress = 0, 0
		KH2Sora.Log("live: reset client cvars=%d", back)
	end
end)

local function ready()
	net.Start("kh2sora_live_ready")
	NetEnd.server()
end
hook.Add("InitPostEntity", "kh2sora_live", ready)
if IsValid(LocalPlayer()) then ready() end -- Lua refresh
