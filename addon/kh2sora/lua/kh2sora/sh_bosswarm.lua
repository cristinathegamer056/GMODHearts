-- core/bosswarm.lua's glue, on the server and on each client: only where kh2sora_feature_bosses is 1. What there is to read: KH2Sora.BossWarmSteps
-- (sv_boss.lua, cl_boss.lua). With kh2sora_debug_boss 1: "kh2sora: BOSS warm <what> ms=<n>".
KH2Sora = KH2Sora or {}
local Warm = include("kh2sora/core/bosswarm.lua")
local cvOn, cvDebug = GetConVar("kh2sora_feature_bosses"), GetConVar("kh2sora_debug_boss")
local W = Warm.new()

local function ready()
	if not (cvOn and cvOn:GetBool() and KH2Sora.BossWarmSteps) then return false end
	if SERVER then return player.GetHumans()[1] ~= nil end
	return IsValid(LocalPlayer())
end
timer.Create("kh2sora_bosswarm", 1, 0, function()
	Warm.list(W, GetGlobal2String("kh2sora_boss_list", ""))
	if W.done then return end
	local t = SysTime()
	local what, err = Warm.tick(W, ready(), KH2Sora.BossWarmSteps)
	if err then KH2Sora.Log("BOSS warm %s failed: %s", what, err)
	elseif what and cvDebug and cvDebug:GetBool() then KH2Sora.Log("BOSS warm %s ms=%.1f", what, (SysTime() - t) * 1000) end
end)
