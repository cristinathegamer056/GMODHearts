-- Gen table loader glue (release plan Task 1): KH2Sora.GenLoad = this realm's core/genload.lua reader with GMod's file
-- functions. Every reader of a kh2sora/gen/*.lua table goes through it (see core/genload.lua's header).
--   kh2sora_feature_ownbuild (replicated, 1; a 0 counts only with the dev marker file, sv_ownbuild.lua): 0 = tests only (the server AddCSLuaFiles the tables,
--     kh2sora_init.lua); 1 = the server sends none and publishes a hash per table; each client reads its own build.
--   Server: Global2 "kh2sora_gen_mode" = "own" | "lua"; with "own" also Global2 "kh2sora_gen:<rel>" = hash per file in
--     its gen folder, log "kh2sora: GEN serve rel=<rel> hash=<h>" per file (map start only);
--     hash "-" = a known table this server lacks.
--   Client: tables read at file load (KH2Sora.GenLoad:when) wait for the server's mode and their own hash (a Think hook
--     polls the Global2 values, then removes itself). Log per rel: "kh2sora: GEN <state> rel=... here=... server=... use=0|1".
--   A mid-map toggle (dev marker) logs "kh2sora: GEN ownbuild changed <old> -> <new>: takes effect after a map change" and reloads
--   nothing.
--   Debug (client, set_as or console): kh2sora_debug_gen 1 also reports at once.
--   Debug: server kh2sora_dbg_maprestart (debug tools) reloads the map (a live "set feature.ownbuild 1" then takes
--   effect: a "+kh2sora_feature_ownbuild 1" on the command line does not work, the ConVar does not exist yet then).
--   Client kh2sora_debug_gen 1 (client ConVar, default 0) logs, once the tables are decided, one
--   "kh2sora: GEN cache rel=<rel> present=0|1" per table the server published (present = the server's copy is on this
--   client's LUA path, i.e. it was sent); the client command kh2sora_dbg_gen_cache logs the same at any time.
KH2Sora = KH2Sora or {}
local GenLoad = include("kh2sora/core/genload.lua")
KH2Sora.GenLoadCore = GenLoad

local cvOwn = GetConVar("kh2sora_feature_ownbuild")
local cvLocalLua = GetConVar("sv_allowcslua") -- 1 = include() on a client also finds that client's own Lua files
local MODE_KEY, HASH_KEY = "kh2sora_gen_mode", "kh2sora_gen:"
local GEN_DIR = "kh2sora/gen/"

local io = {
	realm = SERVER and "server" or "client",
	read_own = function(rel) return file.Read("lua/" .. rel, "GAME") end,
	lua_exists = function(rel) return file.Exists(rel, "LUA") end,
	include = function(rel) return include(rel) end,
	compile = function(src, rel)
		local fn = CompileString(src, rel, false)
		if type(fn) ~= "function" then return nil end
		setfenv(fn, {})
		return fn
	end,
	ownbuild = function() return cvOwn ~= nil and cvOwn:GetBool() end,
	server_mode = function()
		local m = GetGlobal2String(MODE_KEY, "")
		if m == "" then return nil end
		return m
	end,
	server_hash = function(rel)
		local h = GetGlobal2String(HASH_KEY .. rel, "")
		if h == "" then return nil end
		return h
	end,
	publish = function(rel, h)
		SetGlobal2String(HASH_KEY .. rel, h)
		KH2Sora.Log("GEN serve rel=%s hash=%s", rel, h)
	end,
	log = function(fmt, ...) KH2Sora.Log(fmt, ...) end,
	local_lua = function() return cvLocalLua ~= nil and cvLocalLua:GetBool() end,
}

local L = GenLoad.new(io)
KH2Sora.GenLoad = L

local KNOWN = GenLoad.known_rels(include("kh2sora/core/forms.lua").DEFS) -- the gen tables a build has (Convert-Sora)

-- every known gen table plus any other this server has (its own disk; the LUA path on a server is its addons' lua folders)
local function serverRels()
	local out, seen = {}, {}
	for _, rel in ipairs(KNOWN) do seen[rel] = true; out[#out + 1] = rel end
	for _, f in ipairs(file.Find(GEN_DIR .. "*.lua", "LUA") or {}) do
		if not seen[GEN_DIR .. f] and not GenLoad.SERVER_ONLY[GEN_DIR .. f] and not GenLoad.map_only(GEN_DIR .. f) and not GenLoad.own_only(GEN_DIR .. f) then out[#out + 1] = GEN_DIR .. f end
	end
	table.sort(out)
	return out
end

if SERVER then
	local own = io.ownbuild() or KH2Sora.DevSendTables ~= true -- nothing was sent (kh2sora_init.lua)
	if own then L:publish(serverRels()) end
	SetGlobal2String(MODE_KEY, own and "own" or "lua")
	-- test tool (kh2sora_debug_tools 1, host / console only): reload this map, so a live "set feature.ownbuild" takes
	-- effect (test trees with the dev marker: sv_ownbuild.lua keeps the 0 over the map change; clients reconnect; a live session goes on). Log "kh2sora: debug: maprestart <map>"
	-- kh2sora_dbg_maprestart [map]: another installed map instead (the map change of the dedicated server test)
	concommand.Add("kh2sora_dbg_maprestart", function(ply, _, args)
		if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then return end
		local cv = GetConVar("kh2sora_debug_tools")
		if not (cv and cv:GetBool()) then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_maprestart refused: kh2sora_debug_tools is 0")
		end
		local map = args[1] or game.GetMap()
		if not map:match("^[%w_]+$") or not file.Exists("maps/" .. map .. ".bsp", "GAME") then
			return KH2Sora.Log("debug: ERROR kh2sora_dbg_maprestart: no map %s", map)
		end
		-- a test session's live reader (sv_live.lua) stays on: the reload is a new Lua state, armed only by the seed file
		if KH2Sora.Live and KH2Sora.Live.rearm then KH2Sora.Live.rearm() end
		KH2Sora.Log("debug: maprestart %s ownbuild=%d", map, io.ownbuild() and 1 or 0)
		RunConsoleCommand("changelevel", map)
	end)
end

if CLIENT then
	local cvDebug = CreateClientConVar("kh2sora_debug_gen", "0", false, false,
		"1 = log GEN cache lines (was each gen table sent by the server?) once the tables are decided", 0, 1)

	local function cacheReport() -- the known tables plus every rel this client decided
		local seen, list = {}, {}
		for _, rel in ipairs(KNOWN) do seen[rel] = true end
		for rel in pairs(L:known()) do seen[rel] = true end
		for rel in pairs(seen) do list[#list + 1] = rel end
		table.sort(list)
		local sent = 0
		for _, rel in ipairs(list) do
			local p = file.Exists(rel, "LUA")
			if p then sent = sent + 1 end
			KH2Sora.Log("GEN cache rel=%s present=%d", rel, p and 1 or 0)
		end
		KH2Sora.Log("GEN cache total=%d present=%d mode=%s", #list, sent, io.server_mode() or "-")
	end
	concommand.Add("kh2sora_dbg_gen_cache", cacheReport)
	-- live "set_as humanN kh2sora_debug_gen 1" (a "+kh2sora_debug_gen 1" on the command line is too early: Unknown command)
	cvars.AddChangeCallback("kh2sora_debug_gen", function(_, _, new)
		if tonumber(new) == 1 then cacheReport() end
	end, "kh2sora_genload")

	hook.Add("Think", "kh2sora_genload", function()
		if L:poll() > 0 then return end
		hook.Remove("Think", "kh2sora_genload")
		if io.server_mode() and cvDebug:GetBool() then cacheReport() end
	end)
end
