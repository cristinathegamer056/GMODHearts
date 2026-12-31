-- TEST ONLY: core/gcstep.lua's glue. kh2sora_test_gcstep <steps a frame> on a client, kh2sora_test_gcstep_sv <steps a tick> on the server; 0 (default):
-- no hook at all; -1: a pace of its own (Gc.follow). Only while a boss fight runs. Not saved. Log, 5 s after a fight and when it is switched off:
--   kh2sora: GCSTEP cl|sv frames=<n> steps=<n> ms=<n> a frame, rounds=<n> longest=<n> ms (of 8 steps)
-- It moves the collector of the whole realm, other addons' garbage too: never a default without the user's word.
KH2Sora = KH2Sora or {}
local Gc = include("kh2sora/core/gcstep.lua")
local NAME = SERVER and "kh2sora_test_gcstep_sv" or "kh2sora_test_gcstep"
local WHERE, EVENT = SERVER and "sv" or "cl", SERVER and "Tick" or "Think"
local HELP = "TEST ONLY: small steps of Lua's garbage collector per frame during a boss fight (0 = none; try 128; -1 = as many as its stops need)"
local cv = SERVER and CreateConVar(NAME, "0", 0, HELP) or CLIENT and CreateClientConVar(NAME, "0", false, false, HELP)
local G, ended = Gc.new(), nil

local function fighting()
	if SERVER then return KH2Sora.BossFightOn ~= nil and KH2Sora.BossFightOn() end
	return KH2Sora.BossList ~= nil and KH2Sora.BossList()[1] ~= nil
end
local function say()
	local l = Gc.line(G)
	if l then KH2Sora.Log("GCSTEP %s %s", WHERE, l) end
end
local function set(n)
	say()
	if n < 1 and n ~= -1 then return hook.Remove(EVENT, "kh2sora_gcstep") end
	G = Gc.new()
	hook.Add(EVENT, "kh2sora_gcstep", function()
		local on = fighting()
		local bad
		if n == -1 then bad = Gc.follow(G, on, SysTime, collectgarbage) else bad = Gc.tick(G, n, on, SysTime, collectgarbage) end
		if bad then
			hook.Remove(EVENT, "kh2sora_gcstep")
			return KH2Sora.Log("GCSTEP %s off after an error: %s", WHERE, G.bad)
		end
		if on then ended = nil return end
		ended = ended or SysTime()
		if G.frames > 0 and SysTime() - ended > 5 then say() end
	end)
end
cvars.AddChangeCallback(NAME, function(_, _, new) set(tonumber(new) or 0) end, "kh2sora_gcstep")
if cv and cv:GetInt() ~= 0 then set(cv:GetInt()) end
