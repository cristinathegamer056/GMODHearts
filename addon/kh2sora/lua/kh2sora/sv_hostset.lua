-- kh2sora_set_feature <key> <0|1>: the GMODHearts page's switches (core/hostset.lua ROWS), server side. The page only asks; who
-- may is decided here, from the player entity the engine gives with the command (nothing a client sends). Host, superadmin
-- or the server console; a plain admin is refused. Only the listed switches, only 0 or 1.
-- Saving (decided, 2026-12-15): GMod resets our ConVars at every map change (measured, docs/DEDI_LIVE.md), so the choices of
-- HostSet.keeps lie in data/kh2sora/host_features.txt and are set again here at every map start. Only this command and
-- KH2Sora.HostKeep(ply, ConVar name, value) write the file (HostKeep: the levels, numbers and Keyblades, HostSet.SETTINGS; called by
-- their server commands in sh_player_class.lua after the host / admin check), each with its value checked: what the console, server.cfg or a live file sets in a ConVar is never saved. Only what
-- differs from the default is in it, so a switch nobody touched follows a later version's default. server.cfg runs after this: it wins.
-- A saved Kingdom Key as a form's second Keyblade comes back only if Keyblades is on at load (a saved choice; server.cfg runs later).
-- A test copy neither restores nor saves: tools\Start-Copy.ps1 / Start-Srcds.ps1 put data/kh2sora/test_copy.txt there (not in
-- the addon folder, so in no release).
-- Logs "kh2sora: FEATURE saved choices back: <key> <0|1>, ..", "kh2sora: FEATURE <key> <0|1> by=<EntIndex, 0 = console>", "FEATURE refused ply=<n> (host or superadmin only)", "ERROR usage: .."
if not SERVER then return end
KH2Sora = KH2Sora or {}
local HostSet = include("kh2sora/core/hostset.lua")
assert(HostSet, "kh2sora: core/hostset.lua did not load")

local FILE, TEST = "kh2sora/host_features.txt", "kh2sora/test_copy.txt"
local TESTCOPY = file.Exists(TEST, "DATA")
local saved = TESTCOPY and {} or HostSet.decode(file.Read(FILE, "DATA"))

local back = {}
local function restore(name, cvar, v)
	local c = GetConVar(cvar)
	c:SetString(v)
	local now = c:GetString()
	if now ~= v then return KH2Sora.Log("ERROR FEATURE saved choice %s %s not taken: %s", name, v, now) end
	back[#back + 1] = name .. " " .. v
end
for _, r in ipairs(HostSet.ROWS) do
	local v = saved[r.key]
	if v then restore(r.key, r.switch, tostring(v)) end
end
for _, r in ipairs(HostSet.SETTINGS) do
	local v = saved[r.cvar]
	-- the Kingdom Key is a form's second Keyblade only with the Keyblades feature: without it he would hold none
	if v and not (r.form and v == "00" and GetConVar("kh2sora_feature_keyblades"):GetString() ~= "1") then
		restore(r.cvar, r.cvar, v)
	end
end
if #back > 0 then KH2Sora.Log("FEATURE saved choices back: %s", table.concat(back, ", ")) end

local LATER = "kh2sora_hostsave"
local function write()
	timer.Remove(LATER)
	local text = HostSet.encode(saved)
	if text == "" then return file.Delete(FILE) end
	file.CreateDir("kh2sora")
	file.Write(FILE, text)
end
local function put(name, cvar, v) -- -> changed
	if TESTCOPY then return false end
	if tostring(v) == GetConVar(cvar):GetDefault() then v = nil end
	if saved[name] == v then return false end
	saved[name] = v
	return true
end
local function whoIs(ply)
	local there = IsValid(ply)
	return { console = not there, single = game.SinglePlayer(), host = there and ply:IsListenServerHost(),
		super = there and ply:IsSuperAdmin(), dedicated = game.IsDedicated() }
end

local due = false
local function writeDue()
	if due then write() end
	due = false
end
function KH2Sora.HostKeep(ply, cvar, value)
	local v = HostSet.value(cvar, value)
	if not v or not HostSet.keeps(whoIs(ply)) or not put(cvar, cvar, v) then return end
	due = true
	timer.Create(LATER, 1, 1, writeDue) -- a slider sends many values while it is dragged
end
hook.Add("ShutDown", LATER, writeDue) -- also at a map change

concommand.Add("kh2sora_set_feature", function(ply, _, args)
	local who = whoIs(ply)
	if not HostSet.allowed(who) then
		local now = CurTime() -- a client that asks all the time does not fill the server's log
		if now >= (ply.kh2sora_hostset_log or 0) then
			ply.kh2sora_hostset_log = now + 1
			KH2Sora.Log("FEATURE refused ply=%d (host or superadmin only)", ply:EntIndex())
		end
		return
	end
	local row, v = HostSet.parse(args[1], args[2])
	if not row then return KH2Sora.Log("ERROR usage: kh2sora_set_feature <key> 0|1") end
	RunConsoleCommand(row.switch, tostring(v))
	if HostSet.keeps(who) and put(row.key, row.switch, v) then write() end
	KH2Sora.Log("FEATURE %s %d by=%d", row.key, v, who.console and 0 or ply:EntIndex())
end, nil, "Host / superadmin: switch a GMODHearts feature on (1) or off (0)")

-- test tool (kh2sora_debug_tools 1; host / console): what the server's ConVars hold now. Log "debug: host values hud=1 drive=0 .."
concommand.Add("kh2sora_dbg_host_values", function(ply)
	if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then return end
	if GetConVar("kh2sora_debug_tools"):GetString() ~= "1" then
		return KH2Sora.Log("debug: ERROR kh2sora_dbg_host_values refused: kh2sora_debug_tools is 0")
	end
	local out = {}
	for _, r in ipairs(HostSet.ROWS) do out[#out + 1] = r.key .. "=" .. GetConVar(r.switch):GetString() end
	for _, r in ipairs(HostSet.SETTINGS) do out[#out + 1] = r.cvar .. "=" .. GetConVar(r.cvar):GetString() end
	KH2Sora.Log("debug: host values %s", table.concat(out, " "))
end)
