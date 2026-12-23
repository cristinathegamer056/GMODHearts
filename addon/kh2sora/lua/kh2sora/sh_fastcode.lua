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
-- a start of the game with too little room (core/fastcode.lua): one line, once a map, only with kh2sora_debug_tools 1: live it also came in starts that ran
-- well (2026-12-22), so it proves nothing and no player is told to start the game again
local W = Fast.watch(SysTime)
timer.Create("kh2sora_fastcode", 1, 0, function()
	local n = F.on and Fast.look(W)
	if not n then return end
	timer.Remove("kh2sora_fastcode")
	local tools = GetConVar("kh2sora_debug_tools")
	if not (tools and tools:GetBool()) then return end
	KH2Sora.Log("JIT %s: timed loop slow in %d of %d looks, best %.1f us", SERVER and "server" or "client", n, Fast.LOOKS, (W.best or 0) * 1e6)
end)
cvars.AddChangeCallback(NAME, function(_, _, new) set(tonumber(new) == 1) end, "kh2sora_fastcode")
