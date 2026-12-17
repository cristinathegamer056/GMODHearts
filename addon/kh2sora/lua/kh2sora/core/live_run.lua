-- Run id and reader state of the live file (pure, tests/test_live_run.lua; no GMod globals).
-- tools\Start-Copy.ps1 gives each launch an id: it writes garrysmod/data/kh2sora/live.txt as the single line
-- "#run <id>" and the seed live_enable.txt as "1 <id>". tools\Send-Live.ps1 appends to that file (and recreates it with
-- the same header if it is gone or empty). The Reader below is what sv_live.lua polls every tick: a file is trusted
-- (read from its start, or on from where we are) only if its first line is a COMPLETE "#run <this id>" line. A shrunk,
-- vanished or replaced file is checked again; one that is not this run's is skipped to just after its last whole line,
-- so an earlier run's commands are never replayed and a half-written line never runs.
local LiveRun = {}

local HEADLEN = 64    -- bytes of the file start kept to notice a replaced file
local PEEK = 128      -- bytes read to check the header line
local TAILSCAN = 4096 -- bytes scanned back from the end for the last newline

-- "1 <id>" (seed) -> id | nil
function LiveRun.parse_seed(text)
	return (tostring(text or ""):match("^%s*1[ \t]+([%w%-_]+)"))
end

-- "1 <id> dedicated" -> true: the seed of tools\Start-Srcds.ps1 -Live (the test dedicated server games\srcds, never a
-- real one). A dedicated server runs the live file only with this seed; a plain "1 <id>" seed keeps it off there.
function LiveRun.seed_dedicated(text)
	return tostring(text or ""):match("^%s*1[ \t]+[%w%-_]+[ \t]+dedicated%s*$") ~= nil
end

-- the seed text of a run (nil id -> nil): sv_live.lua Live.rearm writes it before kh2sora_dbg_maprestart reloads the map
function LiveRun.seed_text(id, dedicated)
	if not id then return nil end
	return "1 " .. id .. (dedicated and " dedicated" or "") .. "\n"
end

-- Where a `console` line runs: "server" (the server console, no player: the debug commands' host checks pass and
-- "host" means the first human) or "host" (the first human's client, as he typed it). On a dedicated server nobody is
-- the listen host, so a kh2sora_dbg_* command the server has would be refused "host only" from a client: it runs on
-- the server console. Everything else (moves, kill, kh2sora_become, client-only debug commands) stays on the client.
--   text: the console line; dedicated: game.IsDedicated(); server_cmds: set of the server's command names
function LiveRun.console_route(text, dedicated, server_cmds)
	if not dedicated then return "host" end
	local name = tostring(text or ""):match("^%s*(%S+)")
	if name and name:match("^kh2sora_dbg_") and server_cmds and server_cmds[name] then return "server" end
	return "host"
end

-- first bytes of the live file -> id | nil. The header line must be complete (ends with a newline).
function LiveRun.parse_header(head)
	return (tostring(head or ""):match("^#run[ \t]+([%w%-_]+)[ \t]*\r?\n"))
end

function LiveRun.header(id)
	return "#run " .. id
end

-- first bytes (up to PEEK) of a file of `size` bytes -> id | "wait" | nil
--   "wait": the first line is not finished yet (no newline in a file that is all we have): decide later
function LiveRun.check_header(first, size)
	local id = LiveRun.parse_header(first)
	if id then return id end
	if not first:find("\n", 1, true) and #first >= size and size < PEEK then return "wait" end
	return nil
end

-- offset just after the last "\n" of the file (a trailing half-written line stays unread); no newline near the end
-- (a huge single line) or a file that can not be read right now (locked by its writer): the file size.
function LiveRun.whole_end(fs, size)
	if size <= 0 then return 0 end
	local from = math.max(0, size - TAILSCAN)
	local tail = fs.read(from, size - from) or ""
	if tail == "" then return size end
	local last
	local i = 0
	while true do
		i = tail:find("\n", i + 1, true)
		if not i then break end
		last = i
	end
	if last then return from + last end
	if from == 0 then return 0 end -- one unfinished line from the very start
	return size
end

-- ---------- Reader ----------
-- fs = { size() -> n | nil (no file), read(offset, len) -> string }
-- split = Policy.split. poll() -> lines, notes   (notes: strings for the log, each already without "live: ")
local Reader = {}
Reader.__index = Reader
LiveRun.Reader = Reader

local function whole_end_of(fs)
	local size = fs.size()
	return size and LiveRun.whole_end(fs, size) or 0
end

function Reader.new(fs, split, runId, maxRead)
	local r = setmetatable({
		fs = fs, split = split, runId = runId, maxRead = maxRead or 65536,
		head = "", skipping = false, pending = nil, decided = false,
	}, Reader)
	r.offset = whole_end_of(fs)
	return r
end

-- Off / not ready: follow the end so lines written meanwhile never run; the file is checked again afterwards.
function Reader:follow_end()
	self.offset, self.head, self.skipping, self.pending, self.decided = whole_end_of(self.fs), "", false, nil, false
end

function Reader:restart(why)
	self.offset, self.head, self.skipping, self.decided = 0, "", false, false
	self.pending = why
end

function Reader:poll()
	local fs, notes = self.fs, {}
	local size = fs.size()
	if not size then
		if self.offset > 0 or self.decided then self:restart("gone") end
		return {}, notes
	end
	-- locked while its writer appends: the size is known, but nothing can be read. Not a replaced file: look again next
	-- poll (it was "skipped to byte 0" and then replayed whole, live run of 2026-12-15).
	if size > 0 and (fs.read(0, 1) or "") == "" then return {}, notes end
	if size < self.offset then self:restart("truncated or recreated") end
	if self.decided and #self.head > 0 and size > 0 then
		local head = fs.read(0, #self.head) or ""
		if head == "" then return {}, notes end -- locked since the line above
		if head ~= self.head then self:restart("truncated or recreated") end
	end
	if not self.decided then
		if size == 0 then return {}, notes end
		local first = fs.read(0, math.min(size, PEEK)) or ""
		if first == "" then return {}, notes end
		local id = LiveRun.check_header(first, size)
		if id == "wait" then return {}, notes end
		if id and self.runId and id == self.runId then
			if self.pending then
				notes[#notes + 1] = string.format("live.txt %s (run %s), reading from byte 0", self.pending, id)
				local _, e = first:find("\n", 1, true)
				self.offset = e or 0 -- past the header line
			end
			self.pending = nil
		else
			local to = LiveRun.whole_end(fs, size)
			notes[#notes + 1] = string.format("live.txt %s, not this run's file (run %s): skipped to byte %d of %d, not replayed",
				self.pending or "replaced", tostring(self.runId), to, size)
			self.offset, self.pending = to, nil
		end
		self.decided = true
		self.head = fs.read(0, math.min(size, HEADLEN)) or ""
		if #notes > 0 and self.offset == size then return {}, notes end
	end
	if size <= self.offset then return {}, notes end
	local data = fs.read(self.offset, math.min(size - self.offset, self.maxRead)) or ""
	local lines, used, skipping, errs = self.split(data, self.skipping)
	self.offset = self.offset + used
	self.skipping = skipping
	for _, e in ipairs(errs) do notes[#notes + 1] = e end
	return lines, notes
end

-- ---------- testtools: reset / set_as / echo file (sv_live.lua) ----------
-- <who> of `set_as` -> index into humans (player.GetHumans() order) | nil. "host" = the first human, "humanN" = the
-- Nth, a number = that UserID (humans[i].userid).
function LiveRun.resolve_who(spec, humans)
	spec = tostring(spec or "")
	if spec == "host" then return humans[1] and 1 or nil end
	local n = spec:match("^human(%d+)$")
	if n then
		n = tonumber(n)
		return humans[n] and n or nil
	end
	local id = tonumber(spec:match("^%d+$") or "")
	if id then
		for i, h in ipairs(humans) do
			if h.userid == id then return i end
		end
	end
	return nil
end

-- What `reset` removes. e = { class, map (created by the map), npc, nextbot, bot (a bot player) } -> kind | nil.
-- Only things made after the map loaded: NPCs / NextBots, physics props and ragdolls, the debug boxes, and bots.
-- Map entities, humans and everything else stay.
function LiveRun.reset_kind(e)
	if e.bot then return "bot" end
	if e.map then return nil end
	if e.npc or e.nextbot then return "npc" end
	local c = tostring(e.class or "")
	if c == "kh2sora_debug_box" then return "box" end
	if c:match("^prop_physics") or c == "prop_ragdoll" then return "prop" end
	return nil
end

-- One line of data/kh2sora/live_echo.txt: "<server tick> <kind> <text>" (kind ECHO / ERROR / RESET / IDLE). The file
-- is opened, appended and closed per line (file.Append), so a tool sees it at once; console.log comes seconds late.
function LiveRun.echo_line(tick, kind, text)
	text = tostring(text or ""):gsub("[\r\n]+", " ")
	return string.format("%d %s %s\n", tick, kind, text)
end

return LiveRun
