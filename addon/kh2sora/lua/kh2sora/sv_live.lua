-- Live file reader (server). Runs the lines appended to garrysmod/data/kh2sora/live.txt (tools\Send-Live.ps1 -N n
-- '<line>'), one core/live_cmd Runner tick per server tick. Verbs and buttons: see core/live_cmd.lua.
-- OFF unless enabled (project decision, Task 11 fix round 1):
--   * ConVar kh2sora_live_enable (default 0, not archived, not replicated), checked every tick. Honoured only in
--     single player or on a listen server. A dedicated server only with the seed "1 <id> dedicated" that
--     tools\Start-Srcds.ps1 -Live writes into the TEST server games\srcds (pre-flip, I2): there the first human is the
--     "host" (his ready message counts, live input goes to him) and kh2sora_dbg_* commands run on the server console
--     (core/live_run.lua console_route; a client is never the listen host there, so they would be refused).
--   * Enabled by the seed file data/kh2sora/live_enable.txt starting with "1" (tools\Start-Copy.ps1 -Live writes it):
--     read once at load and DELETED, so a stale seed cannot enable a later session.
--   * While off, new lines are skipped (the offset follows the file end) and "kh2sora: live: disabled" is logged once.
--   * Only the single-player / listen-server host's "kh2sora_live_ready" net message counts, and only while enabled
--     (refused: the reader stays off for the session).
-- What lines may do (core/live_policy.lua; each refusal logs "kh2sora: live: ERROR refused ..."):
--   set: kh2sora_* ConVars and feature.* switches only. console: kill, +/-forward/back/moveleft/moveright/jump/duck/walk/
--   attack/attack2, kh2sora_* commands; never ; " or line breaks. spawn: npc_* and prop_physics [model].
-- Reading:
--   * New bytes from an offset every server tick, at most 64 KB a tick (also after a restart); only whole lines.
--     A line over 4 KB is dropped with an ERROR.
--   * Lines already in the file when the server loads are skipped (old sessions); lines appended after that run.
--   * Starts once the host's client reports it is in game (client ConVars exist, `console` has a player).
--   * Never replays (core/live_run.lua Reader): a file is only read when its first line is a complete "#run <id>" line
--     with this session's run id (seed "1 <id>"); a smaller / vanished / replaced file (first 64 bytes changed) is
--     checked again, read from byte 0 if it is this run's, else skipped to just after its last whole line.
--     Start-Copy empties live.txt to "#run <id>" before every launch; Send-Live keeps the header.
--   * Ticks are server ticks (66/s at the default tickrate).
--   * waitfor facts, for the first human player ("host"): player (alive), dead, sora, air (alive, off the ground),
--     ground.
-- Logs:
--   kh2sora: live: enabled by data/kh2sora/live_enable.txt (seed deleted)
--   kh2sora: live: disabled (kh2sora_live_enable 0; launch with Start-Copy.ps1 -Live)
--   kh2sora: live: reading data/kh2sora/live.txt from byte N (tick <s per server tick> s[, dedicated])
--   kh2sora: live: set k = v
--   kh2sora: ECHO text
--   kh2sora: live: console <command>     (run as the host typed it: host:ConCommand; no host: server console)
--   kh2sora: live: spawn <class> -> #<entindex>
--   kh2sora: live: ERROR <why> in: <line>  (bad line; also waitfor timeouts, failed spawns, refusals, long lines)
--   kh2sora: live: live.txt truncated or recreated (run <id>), reading from byte 0
--   kh2sora: live: live.txt truncated or recreated, not this run's file (run <id>): skipped to byte N of M, not replayed
--   kh2sora: live: set_as <nick> k = v
--   kh2sora: live: reset npcs=N props=N boxes=N bots=N cvars=N respawned=N healed=N
-- Echo file (testtools): data/kh2sora/live_echo.txt gets one line per ECHO / ERROR / RESET and an IDLE line when the
-- queue runs dry (core/live_run.lua echo_line), opened + closed per line, so tools\Run-Live.ps1 sees an "ECHO SHOT .."
-- at once and takes the screenshot then (console.log is written seconds late). Emptied at each launch.
-- Input hand-off to Task 12 (cl_input.lua): every tick a press/hold/stick is running, the server sends
-- net "kh2sora_live" type 1 to the HOST's client only (duel task 5: it went to every client, so a second human on a
-- listen server pressed / swung along with the host), and one "released" message when it ends. cl_live.lua turns it into
-- KH2Sora.LiveInput (contract documented there).
local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local LiveCmd = include("kh2sora/core/live_cmd.lua")
assert(LiveCmd, "kh2sora: core/live_cmd.lua did not load")
local Policy = include("kh2sora/core/live_policy.lua")
assert(Policy, "kh2sora: core/live_policy.lua did not load")
local LiveRun = include("kh2sora/core/live_run.lua")
assert(LiveRun, "kh2sora: core/live_run.lua did not load")

util.AddNetworkString("kh2sora_live")
util.AddNetworkString("kh2sora_live_ready")

local PATH = "kh2sora/live.txt"
local SEED = "kh2sora/live_enable.txt"
local MSG_INPUT, MSG_SET, MSG_RESET = 1, 2, 3
local ECHO = "kh2sora/live_echo.txt"
local PROP_MODEL = "models/props_junk/wood_crate001a.mdl" -- spawn prop_physics without a model

local cvEnable = CreateConVar("kh2sora_live_enable", "0", FCVAR_NONE,
	"1 = run garrysmod/data/kh2sora/live.txt (test copies; single player / listen server only)", 0, 1)

local Live = KH2Sora.Live or {}
KH2Sora.Live = Live
Live.runner = Live.runner or LiveCmd.Runner.new()

local function fileSize()
	local s = file.Size(PATH, "DATA")
	if not s or s < 0 then return nil end
	return s
end

local FS = {
	size = fileSize,
	read = function(off, len)
		local f = file.Open(PATH, "rb", "DATA")
		if not f then return "" end
		f:Seek(off)
		local d = f:Read(len) or ""
		f:Close()
		return d
	end,
}
Live.ready = Live.ready or #player.GetHumans() > 0 -- a Lua refresh with players in

-- Seed: read once, delete, never again.
if file.Exists(SEED, "DATA") then
	local s = file.Read(SEED, "DATA") or ""
	file.Delete(SEED)
	Live.runId = LiveRun.parse_seed(s) -- this launch's run id (Start-Copy.ps1 -Live writes "1 <id>"), nil = unknown
	Live.dedicatedSeed = LiveRun.seed_dedicated(s)
	file.Write(ECHO, "") -- a fresh echo file per launch (Start-Copy empties it too)
	if s:match("^%s*1") then
		RunConsoleCommand("kh2sora_live_enable", "1")
		KH2Sora.Log("live: enabled by data/%s (seed deleted)%s", SEED, Live.dedicatedSeed and " dedicated" or "")
	end
end

-- kh2sora_dbg_maprestart (sh_gen.lua): this run's seed again, so the reader is on after the map reload too
function Live.rearm()
	local seed = cvEnable:GetBool() and LiveRun.seed_text(Live.runId, Live.dedicatedSeed) or nil
	if seed then file.Write(SEED, seed) end
end

-- Reader state survives a Lua refresh. A new file at load starts at its last whole line (what an earlier session left
-- is skipped); the first line must still be this run's header before anything is read (core/live_run.lua).
if Live.reader then
	Live.reader.runId = Live.runId or Live.reader.runId
else
	Live.reader = LiveRun.Reader.new(FS, Policy.split, Live.runId, Policy.MAX_READ)
end

local function allowed()
	return cvEnable:GetBool() and (not game.IsDedicated() or Live.dedicatedSeed == true)
end

local function saidDisabled()
	if Live.saidDisabled then return end
	KH2Sora.Log("live: disabled (kh2sora_live_enable 0; launch with Start-Copy.ps1 -Live)")
	Live.saidDisabled = true
end

-- Only the host counts, and only while enabled (refused = the reader stays off this session).
net.Receive("kh2sora_live_ready", function(_, ply)
	local isHost = game.SinglePlayer() or (IsValid(ply) and ply:IsListenServerHost())
		or (game.IsDedicated() and IsValid(ply) and ply == player.GetHumans()[1])
	if not isHost then return end
	if not allowed() then return saidDisabled() end
	Live.ready = true
end)


-- Gate, checked every tick. Off: follow the file end so the lines written meanwhile never run.
local function gate()
	if not Live.ready then return false end
	if not allowed() then
		saidDisabled()
		Live.reading = false
		Live.reader:follow_end() -- also clears a pending restart
		return false
	end
	if not Live.reading then
		Live.reading = true
		Live.saidDisabled = false
		KH2Sora.Log("live: reading data/%s from byte %d (tick %.4f s%s)", PATH, Live.reader.offset, engine.TickInterval(),
			game.IsDedicated() and ", dedicated" or "")
	end
	return true
end

-- New whole lines since the last call (may be empty); at most Policy.MAX_READ bytes. All the decisions (replaced or
-- truncated file, run id, skip to the last whole line) are core/live_run.lua's Reader.
local function readLines()
	local lines, notes = Live.reader:poll()
	for _, n in ipairs(notes) do KH2Sora.Log("live: %s", n) end
	return lines
end

local function host()
	return player.GetHumans()[1]
end

-- live input / set messages go to the host's own client only (single player: the one player; listen server: the
-- player for whom IsListenServerHost is true), never to other clients
local function sendHost()
	if game.IsDedicated() then
		local h = host()
		if IsValid(h) then NetEnd.to(h) end
		return
	end
	for _, p in ipairs(player.GetHumans()) do
		if game.SinglePlayer() or p:IsListenServerHost() then return NetEnd.to(p) end
	end
end

local function facts()
	local f = {}
	local p = host()
	if IsValid(p) then
		if p:Alive() then
			f.player = true
			if p:OnGround() then f.ground = true else f.air = true end
		else
			f.dead = true
		end
		if KH2Sora.IsSora(p) then f.sora = true end
	end
	return f
end

-- testtools: one line to the echo file (only reached while the reader runs: the Tick hook's gate passed)
local function echoFile(kind, text)
	file.Append(ECHO, LiveRun.echo_line(engine.TickCount(), kind, text))
end

local function refuse(msg, line)
	KH2Sora.Log("live: ERROR %s in: %s", msg, line)
	echoFile("ERROR", msg .. " in: " .. line)
end

-- ConVars an earlier `set` / `set_as` touched (reset puts them back to their defaults)
Live.touched = Live.touched or {}

local function applySet(k, v)
	local line = "set " .. k .. " " .. v
	local name, why = Policy.set_name(k)
	if not name then return refuse(why, line) end
	local ok
	ok, why = Policy.set_value_ok(v)
	if not ok then return refuse(why, line) end
	if GetConVar(name) then RunConsoleCommand(name, v) end
	Live.touched[name] = true
	net.Start("kh2sora_live")
	net.WriteUInt(MSG_SET, 4)
	net.WriteString(name)
	net.WriteString(v)
	sendHost()
	KH2Sora.Log("live: set %s = %s", k, v)
end

local function runConsole(text)
	local ok, why = Policy.console_ok(text)
	if not ok then return refuse(why, "console " .. text) end
	local route = LiveRun.console_route(text, game.IsDedicated(), concommand.GetTable())
	KH2Sora.Log("live: console %s%s", text, route == "server" and " (server)" or "")
	local p = host()
	if route == "host" and IsValid(p) then
		p:ConCommand(text)
	else
		game.ConsoleCommand(text .. "\n")
	end
end

local function spawnEnt(class, model)
	local line = "spawn " .. class .. (model and (" " .. model) or "")
	local ok, why = Policy.spawn_ok(class, model)
	if not ok then return refuse(why, line) end
	local p = host()
	if not IsValid(p) then return refuse("spawn: no player", line) end
	local e = ents.Create(class)
	if not IsValid(e) then return refuse("spawn: unknown entity class", line) end
	if class == "prop_physics" then e:SetModel(model or PROP_MODEL) end
	local start = p:EyePos()
	local tr = util.TraceLine({ start = start, endpos = start + p:GetAimVector() * 200, filter = p })
	e:SetPos(tr.HitPos + tr.HitNormal * 16)
	e:Spawn()
	e:Activate()
	KH2Sora.Log("live: spawn %s -> #%d", class, e:EntIndex())
end

-- testtools: `set_as <who> <key> <value>`: a client ConVar on another human's client (MP shots: that copy's test camera)
local function applySetAs(who, k, v)
	local line = "set_as " .. who .. " " .. k .. " " .. v
	local name, why = Policy.set_name(k)
	if not name then return refuse(why, line) end
	local ok
	ok, why = Policy.set_value_ok(v)
	if not ok then return refuse(why, line) end
	local humans = player.GetHumans()
	local list = {}
	for i, p in ipairs(humans) do list[i] = { userid = p:UserID() } end
	local i = LiveRun.resolve_who(who, list)
	if not i then return refuse("set_as: no such human '" .. who .. "'", line) end
	local p = humans[i]
	Live.touched[name] = true
	net.Start("kh2sora_live")
	net.WriteUInt(MSG_SET, 4)
	net.WriteString(name)
	net.WriteString(v)
	NetEnd.to(p)
	KH2Sora.Log("live: set_as %s %s = %s", p:Nick(), name, v)
end

-- testtools: `reset`: back to a fresh copy between two scripts (a script run after another started with Sora dead:
-- the earlier file's NPCs). Removes what core/live_run.lua reset_kind names, respawns a dead human / heals a live one,
-- puts every touched ConVar back to its default (server ConVars here, client ones on every human's client).
local function doReset()
	local n = { npc = 0, prop = 0, box = 0, bot = 0 }
	for _, b in ipairs(player.GetBots()) do
		n.bot = n.bot + 1
		b:Kick("kh2sora live reset")
	end
	for _, e in ipairs(ents.GetAll()) do
		if IsValid(e) and not e:IsPlayer() then
			local kind = LiveRun.reset_kind({ class = e:GetClass(), map = e:CreatedByMap(), npc = e:IsNPC(),
				nextbot = e:IsNextBot() })
			if kind then
				n[kind] = n[kind] + 1
				e:Remove()
			end
		end
	end
	local names, cv = {}, 0
	for name in pairs(Live.touched) do
		names[#names + 1] = name
		local c = GetConVar(name)
		if c and c:GetString() ~= c:GetDefault() then RunConsoleCommand(name, c:GetDefault()) end
		cv = cv + 1
	end
	table.sort(names)
	Live.touched = {}
	if #names > 0 then
		net.Start("kh2sora_live")
		net.WriteUInt(MSG_RESET, 4)
		net.WriteUInt(#names, 12)
		for _, name in ipairs(names) do net.WriteString(name) end
		NetEnd.to(player.GetHumans())
	end
	local respawned, healed = 0, 0
	for _, p in ipairs(player.GetHumans()) do
		if p:Alive() then
			p:SetHealth(p:GetMaxHealth())
			p:SetLocalVelocity(Vector(0, 0, 0))
			if KH2Sora.Reset then KH2Sora.Reset(p, "live") end
			healed = healed + 1
		else
			p:Spawn()
			respawned = respawned + 1
		end
	end
	local msg = string.format("npcs=%d props=%d boxes=%d bots=%d cvars=%d respawned=%d healed=%d", n.npc, n.prop, n.box,
		n.bot, cv, respawned, healed)
	KH2Sora.Log("live: reset %s", msg)
	echoFile("RESET", msg)
end

local inputActive = false
local function sendInput(out)
	local active = out.stick or out.held ~= 0
	if not active and not inputActive then return end
	inputActive = active
	net.Start("kh2sora_live")
	net.WriteUInt(MSG_INPUT, 4)
	net.WriteBool(active)
	if active then
		net.WriteBool(out.stick)
		net.WriteFloat(out.sx)
		net.WriteFloat(out.sy)
		net.WriteUInt(out.held, 32)
		net.WriteUInt(out.pressed, 32)
	end
	sendHost()
end

hook.Add("Tick", "kh2sora_live", function()
	if not gate() then
		if inputActive then sendInput({ stick = false, held = 0 }) end -- turned off mid-press: release
		return
	end
	local r = Live.runner
	for _, line in ipairs(readLines()) do
		r:feed(line)
		Live.busy = true
	end
	local out = r:tick(facts())
	for _, e in ipairs(out.errors) do
		KH2Sora.Log("live: %s", e)
		echoFile("ERROR", (e:gsub("^ERROR ", "")))
	end
	for _, a in ipairs(out.actions) do -- in file order
		if a.verb == "set" then applySet(a.key, a.value)
		elseif a.verb == "console" then runConsole(a.text)
		elseif a.verb == "spawn" then spawnEnt(a.class, a.model)
		elseif a.verb == "echo" then
			KH2Sora.Log("ECHO %s", a.text)
			echoFile("ECHO", a.text)
		elseif a.verb == "reset" then doReset()
		elseif a.verb == "set_as" then applySetAs(a.who, a.key, a.value)
		end
	end
	sendInput(out)
	-- testtools: an IDLE line each time the queue runs dry after work (tools\Run-Live.ps1 knows the file is done)
	if Live.busy and r:idle() then
		Live.busy = false
		echoFile("IDLE", "queue empty")
	end
end)
