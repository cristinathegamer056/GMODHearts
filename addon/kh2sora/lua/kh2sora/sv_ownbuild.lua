-- kh2sora_feature_ownbuild at every map start, before kh2sora_init.lua decides what to send (tests/test_ownbuild.lua).
-- The server never sends its KH2-made tables to players. 0 (= send them, for comparing in tests) counts only where the
-- marker file kh2sora_dev_sendtables.txt lies in OUR addon folder (garrysmod/addons/kh2sora, no other place): git ignores it, so no release has it, and only
-- tools\Genload-Live.ps1 makes it, in its test trees. Without it a 0 (console, server.cfg, a saved one) is put back to 1
-- with one line per server start: "kh2sora: kh2sora_feature_ownbuild 0 is ignored: ...".
-- With it a 0 counts from the next map on, until the server stops: GMod resets the unsaved ConVar at each map change
-- (measured), so it is kept in kh2sora_ownbuild_off (core/procmemo.lua). Log: "kh2sora: GEN ownbuild changed <old> -> <new>: ..".
local Memo = include("kh2sora/core/procmemo.lua")
local NAME = "kh2sora_feature_ownbuild"
local DEV = file.Exists("addons/kh2sora/kh2sora_dev_sendtables.txt", "MOD")
KH2Sora.DevSendTables = DEV -- kh2sora_init.lua sends nothing without it, whatever the ConVar says (also when this file breaks)
local cvOwn = GetConVar(NAME)
local cvOff = CreateConVar("kh2sora_ownbuild_off", "", FCVAR_ARCHIVE, "internal: what was done about ownbuild 0 on the server started at this time")
local function now() return os.time() - SysTime() end
local function keep(v) cvOff:SetString(Memo.put(v, now())) end

local function refuse()
	cvOwn:SetString("1")
	if Memo.get(cvOff:GetString(), now()) ~= "told" then
		print("kh2sora: kh2sora_feature_ownbuild 0 is ignored: this server never sends its Kingdom Hearts II tables to players, "
			.. "every player uses his own build.")
	end
	keep("told")
end

local was = Memo.get(cvOff:GetString(), now())
if was then keep(was) end -- the two clocks drift apart on a server that runs for weeks
if DEV and was == "0" then cvOwn:SetString("0") elseif not cvOwn:GetBool() then refuse() end

cvars.AddChangeCallback(NAME, function(_, old, new)
	if DEV then
		keep(cvOwn:GetBool() and "1" or "0")
		print("kh2sora: GEN ownbuild changed " .. tostring(old) .. " -> " .. tostring(new) .. ": takes effect after a map change")
	elseif not cvOwn:GetBool() then
		refuse()
	end
end, "kh2sora_ownbuild")
