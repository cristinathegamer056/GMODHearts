-- core/fastcode.lua's glue, on each side for itself: the client's kh2sora_fast_code (saved, Screen and controls: "More room for fast code"), the
-- server's kh2sora_fast_code_server (the host's switch, core/hostset.lua; made in kh2sora_init.lua). Both 1 at the start. A change counts at once.
-- Log, once at load and at each change: "kh2sora: JIT client|server room for fast code: <what>".
-- Included first of all (kh2sora_init.lua), so that everything after it compiles into the larger room.
KH2Sora = KH2Sora or {}
local Fast = include("kh2sora/core/fastcode.lua")
local NAME = SERVER and "kh2sora_fast_code_server" or "kh2sora_fast_code"
local cv = SERVER and GetConVar(NAME) or CLIENT and CreateClientConVar(NAME, "1", true, false,
	"1 = more room for LuaJIT's compiled code: the effects run much faster; counts for all addons on your PC. 0 = as LuaJIT has it", 0, 1)
KH2Sora.FastCode = KH2Sora.FastCode or Fast.new(jit) -- (kept when this file is loaded again: not set twice)
local F = KH2Sora.FastCode

local function set(on)
	local what = Fast.set(F, on)
	if what then KH2Sora.Log("JIT %s room for fast code: %s", SERVER and "server" or "client", what) end
end
set(cv ~= nil and cv:GetBool())
-- no place for the compiled code near LuaJIT's library (core/fastroom.lua): its compiler is turned off until there
-- is one, some five times faster than going on like that. Log, at each change: "kh2sora: JIT client|server place for fast code: ..."; the player is
-- told once a map, on the client
local Room = include("kh2sora/core/fastroom.lua")
local SIDE, TEST = SERVER and "server" or "client", SERVER and "kh2sora_test_fastroom_server" or "kh2sora_test_fastroom"
local HELP = "TEST ONLY: 0 = nothing is done when LuaJIT finds no place for its compiled code"
local cvRoom = SERVER and CreateConVar(TEST, "1", FCVAR_NONE, HELP, 0, 1) or CLIENT and CreateClientConVar(TEST, "1", false, false, HELP, 0, 1)
local SAY = {
	none = "none, LuaJIT's compiler is off (tried again every " .. Room.AGAIN .. " s)",
	again = "there is one again, LuaJIT's compiler is on",
	on = "not sure any more, LuaJIT's compiler is on again",
}
local function wanted() return F.on == true and cvRoom:GetBool() end
local R = KH2Sora.FastRoom
if not R then
	R = Room.new(jit, SysTime, function(what, n, us)
		KH2Sora.Log("JIT %s place for fast code: %s", SIDE, SAY[what] or n and ("loop not compiled, cause not sure, %d of %d runs dear, twin %.1f us"):format(n, Room.TRIES, us)
			or "loop not compiled, given up by LuaJIT")
		if what == "none" and KH2Sora.FastRoomTell == nil then KH2Sora.FastRoomTell = CLIENT end
	end, function() return debug.gethook ~= nil and debug.gethook() ~= nil end)
	KH2Sora.FastRoom = R -- (kept when this file is loaded again)
	if R.why then KH2Sora.Log("JIT %s place for fast code: not looked at: %s", SIDE, R.why) end
end
if R.state then
	hook.Add("Think", "kh2sora_fastroom", function()
		Room.step(R, SysTime(), wanted())
		if KH2Sora.FastRoomTell and R.state ~= "off" then KH2Sora.FastRoomTell = nil end -- (found again or switched off before it was said)
		if KH2Sora.FastRoomTell and IsValid(LocalPlayer()) then
			KH2Sora.FastRoomTell = false -- (not again on this map)
			local line = "The game may run slower this time. If it lags, close Garry's Mod and start it again: that can help."
			chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, line)
			if KH2Sora.OwnLine then KH2Sora.OwnLine(line) end
		end
	end)
end
cvars.AddChangeCallback(NAME, function(_, _, new) set(tonumber(new) == 1) end, "kh2sora_fastcode")
