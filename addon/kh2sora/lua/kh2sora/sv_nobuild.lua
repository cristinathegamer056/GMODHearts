-- Tells the owner and the players when this server (or host) has no complete GMODHearts build (core/nobuild.lua).
--   Console: two lines "kh2sora: ..." when the server starts. What was told is kept until the server stops
--   (core/procmemo.lua), so neither a map change nor a switch that server.cfg sets on every map says it again; only
--   files not named yet do (e.g. Drive Forms switched on with a build that lacks them).
--   Chat: one line to a player who picks Sora, once per map (KH2Sora.NoBuildTell, called by KH2Sora.Become).
-- A table counts as there when it really loads (KH2Sora.GenLoad, as its readers take it), not only when a file exists.
-- Loading takes time (50 ms and more for a form), so each file is looked at once per map; a new build needs a restart anyway.
local NoBuild = include("kh2sora/core/nobuild.lua")
local Forms = include("kh2sora/core/forms.lua")
local Memo = include("kh2sora/core/procmemo.lua")

local cvSaid = CreateConVar("kh2sora_nobuild_said", "", FCVAR_ARCHIVE, "internal: the missing build files this server already told its console, and when it was started")

local function isOn(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
local there = {} -- file -> bool
local function has(f)
	if there[f] == nil then
		if f == NoBuild.MODEL then there[f] = file.Exists(f, "GAME")
		else there[f] = KH2Sora.GenLoad:read(f, { shared = true }) ~= nil end
	end
	return there[f]
end

local state
local function look()
	local missing
	state, missing = NoBuild.state(NoBuild.needs(Forms.DEFS, isOn), has)
	local now, ded = os.time() - SysTime(), game.IsDedicated()
	local told = Memo.get(cvSaid:GetString(), now)
	local news = NoBuild.news(told or "", state, missing)
	if news then
		for _, l in ipairs(NoBuild.console(state, missing, ded)) do KH2Sora.Log("%s", l) end
		told = news
	end
	if state ~= "none" then -- a table a complete build may lack: the owner's console only, never the chat
		for _, f in ipairs(NoBuild.server_only(isOn)) do
			local n = not has(f) and NoBuild.news(told or "", "half", { f })
			if n then
				KH2Sora.Log("%s", NoBuild.server_only_line(f, ded))
				told = n
			end
		end
	end
	if told then cvSaid:SetString(Memo.put(told, now)) end -- also without news: the two clocks drift apart on a server that runs for weeks
end
look()
for _, name in ipairs(NoBuild.switches(Forms.DEFS)) do
	cvars.AddChangeCallback(name, look, "kh2sora_nobuild") -- server.cfg runs after this file
end

local toldPly = setmetatable({}, { __mode = "k" })
function KH2Sora.NoBuildTell(ply)
	if state == "ok" or toldPly[ply] or not IsValid(ply) or ply:IsBot() then return end
	toldPly[ply] = true
	local line = NoBuild.chat(state, game.IsDedicated() and "dedicated" or ply:IsListenServerHost() and "host" or "guest")
	if not (KH2Sora.Say and KH2Sora.Say(ply, line)) then ply:ChatPrint(line) end -- (sv_ownlines.lua)
end
