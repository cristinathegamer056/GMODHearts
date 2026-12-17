-- Live commands: parses lines of the per-copy live file (garrysmod/data/kh2sora/live.txt) and turns them into
-- per-tick actions. Pure: no GMod globals (tests/test_live_cmd.lua). Port of Dusklight Hearts core\live_cmd.cpp.
-- Under GMod: local LiveCmd = include("kh2sora/core/live_cmd.lua"). Under LuaJIT tests: require("kh2sora.core.live_cmd").
--
-- sv_live.lua feeds each new line to Runner:feed() and calls Runner:tick() once per SERVER tick (66/s by default;
-- every <ticks> below is server ticks). Lines run in order; `wait N` pauses the queue for N ticks.
--
--   set <key> <value>        a ConVar (`set kh2sora_debug_pad 1`) or a feature switch (`set feature.x 1` =
--                            `set kh2sora_feature_x 1`); also kept as a key read with key()/flag()
-- What sv_live actually lets through (kh2sora_* only, console/spawn allowlists): core/live_policy.lua.
--   press <btn> [ticks]      hold a button for ticks (default 3), "pressed" on the first tick; does not block the queue
--   hold <btn> <ticks>       same, explicit length
--   stick <x> <y> <ticks>    left stick, -1..1 each (y +1 = forward); a new stick line replaces the running one
--   wait <ticks>             block the queue for ticks
--   waitfor <fact> [ticks]   block until sv_live reports <fact> (player, sora, air, ground); error after ticks
--                            (default 1800). Facts are read before the tick's console lines run.
--   console <command>        run a console command as the host player typed it (`console kill`, `console +forward`)
--   spawn <class> [model]    create an entity of <class> in front of the host player
--   echo <text>              log "kh2sora: ECHO <text>"
--   reset                    (testtools) back to a fresh copy between scripts: sv_live.lua removes the NPCs / props /
--                            debug boxes / bots made since the map loaded, respawns or heals every human, and puts every
--                            ConVar an earlier live `set` / `set_as` touched back to its default (follow with
--                            `waitfor player`); tools\Run-Live.ps1 sends it before each file
--   set_as <who> <key> <v>   (testtools) a client ConVar on another human's client (who = host | humanN | UserID), e.g.
--                            the test camera kh2sora_debug_anim_view on a listen-server client copy (MP screenshots)
--   # ...                    comment; blank lines ignored
--
-- Buttons (case-insensitive) are cl_pad.lua's bits (KH2Sora.Pad.BTN, native/kh2pad/kh2pad_core.h):
--   CROSS 0x1 CIRCLE 0x2 SQUARE 0x4 TRIANGLE 0x8 L1 0x10 R1 0x20 L3 0x40 R3 0x80 OPTIONS 0x100 CREATE 0x200
--   PS 0x400 TOUCHPAD 0x800 UP 0x1000 DOWN 0x2000 LEFT 0x4000 RIGHT 0x8000
-- plus live-only bits for the analog triggers (the pad reports them as 0..1, not bits): L2 0x10000, R2 0x20000
-- (a live press = trigger fully pulled). Aliases: positions SOUTH/EAST/WEST/NORTH, Xbox A B X Y LB RB LS RS
-- START BACK LT RT, DUP DDOWN DLEFT DRIGHT, SHARE (= CREATE), TOUCH (= TOUCHPAD).
--
-- parse_line(line) -> cmd | nil (blank/comment) | nil, "ERROR <why>"
--   cmd = { verb = 'set', key, value } | { verb = 'press'|'hold', button, buttons, ticks } | { verb = 'stick', x, y,
--         ticks } | { verb = 'wait', ticks } | { verb = 'waitfor', fact, ticks } | { verb = 'console', text }
--         | { verb = 'spawn', class, model? } | { verb = 'echo', text } | { verb = 'reset' }
--         | { verb = 'set_as', who, key, value }
-- Runner.new() -> r;  r:feed(line);  r:tick(facts) -> out (facts = set of strings, e.g. { player = true })
--   out = { held, pressed (bitmasks), stick (bool), sx, sy, commands = {line}, spawns = {class}, echoes = {text},
--           errors = {"ERROR ..."}, sets = {{key, value}},
--           actions = the set/console/spawn/echo commands of this tick in file order (set()/command() calls first) }
local LiveCmd = {}
local bor = bit.bor -- LuaJIT built-in (GMod is LuaJIT too)

local BTN = {
	CROSS = 0x0001, CIRCLE = 0x0002, SQUARE = 0x0004, TRIANGLE = 0x0008,
	L1 = 0x0010, R1 = 0x0020, L3 = 0x0040, R3 = 0x0080,
	OPTIONS = 0x0100, CREATE = 0x0200, PS = 0x0400, TOUCHPAD = 0x0800,
	UP = 0x1000, DOWN = 0x2000, LEFT = 0x4000, RIGHT = 0x8000,
	L2 = 0x10000, R2 = 0x20000, -- live-only (analog triggers on the pad)
}
LiveCmd.BTN = BTN

local ALIAS = {
	SOUTH = "CROSS", EAST = "CIRCLE", WEST = "SQUARE", NORTH = "TRIANGLE",
	A = "CROSS", B = "CIRCLE", X = "SQUARE", Y = "TRIANGLE",
	LB = "L1", RB = "R1", LS = "L3", RS = "R3", LT = "L2", RT = "R2", START = "OPTIONS", BACK = "CREATE",
	SHARE = "CREATE", TOUCH = "TOUCHPAD",
	DUP = "UP", DDOWN = "DOWN", DLEFT = "LEFT", DRIGHT = "RIGHT",
}

local MAX_TICKS = 100000
local DEFAULT_PRESS = 3
local DEFAULT_WAITFOR = 1800

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function to_int(s)
	if not s or not s:match("^%d+$") then return nil end
	local v = tonumber(s)
	if v > MAX_TICKS then return nil end
	return v
end

local function to_float(s)
	local v = s and tonumber(s)
	if not v or v ~= v then return nil end
	return v
end

local function clamp1(v)
	if v < -1 then return -1 end
	if v > 1 then return 1 end
	return v
end

local function err(msg)
	return nil, "ERROR " .. msg
end

function LiveCmd.button_mask(name)
	local n = string.upper(name or "")
	n = ALIAS[n] or n
	return BTN[n] or 0
end

-- `feature.<name>` -> ConVar kh2sora_feature_<name>; anything else -> nil.
function LiveCmd.feature_cvar(key)
	local n = key:match("^feature%.(.+)$")
	return n and ("kh2sora_feature_" .. n) or nil
end

function LiveCmd.parse_line(raw)
	local line = trim(raw or "")
	if line == "" or line:sub(1, 1) == "#" then return nil end
	local verbRaw, rest = line:match("^(%S+)%s*(.*)$")
	local verb = string.lower(verbRaw)
	local w = {}
	for t in rest:gmatch("%S+") do w[#w + 1] = t end

	if verb == "set" then
		if #w < 2 then return err("set needs <key> <value>") end
		local value = trim(rest:sub(#w[1] + 1))
		return { verb = "set", key = w[1], value = value }
	elseif verb == "press" or verb == "hold" then
		if #w == 0 then return err(verb .. " needs a button") end
		local mask = LiveCmd.button_mask(w[1])
		if mask == 0 then return err("unknown button '" .. w[1] .. "'") end
		if verb == "hold" and #w < 2 then return err("hold needs <button> <ticks>") end
		local ticks = DEFAULT_PRESS
		if #w >= 2 then
			ticks = to_int(w[2])
			if not ticks then return err("bad ticks '" .. w[2] .. "'") end
		end
		if #w > 2 then return err(verb .. " takes <button> [ticks]") end
		return { verb = verb, button = string.upper(w[1]), buttons = mask, ticks = ticks }
	elseif verb == "stick" then
		local x, y, ticks = to_float(w[1]), to_float(w[2]), to_int(w[3])
		if #w ~= 3 or not x or not y or not ticks then return err("stick needs <x> <y> <ticks>") end
		return { verb = "stick", x = clamp1(x), y = clamp1(y), ticks = ticks }
	elseif verb == "wait" then
		local ticks = to_int(w[1])
		if #w ~= 1 or not ticks then return err("wait needs <ticks>") end
		return { verb = "wait", ticks = ticks }
	elseif verb == "waitfor" then
		if #w == 0 or #w > 2 then return err("waitfor needs <fact> [ticks]") end
		local ticks = DEFAULT_WAITFOR
		if #w == 2 then
			ticks = to_int(w[2])
			if not ticks then return err("bad ticks '" .. w[2] .. "'") end
		end
		return { verb = "waitfor", fact = w[1], ticks = ticks }
	elseif verb == "console" then
		if rest == "" then return err("console needs a command") end
		return { verb = "console", text = rest }
	elseif verb == "spawn" then
		if #w < 1 or #w > 2 then return err("spawn needs <class> [model]") end
		return { verb = "spawn", class = w[1], model = w[2] }
	elseif verb == "echo" then
		return { verb = "echo", text = rest }
	elseif verb == "reset" then
		if #w ~= 0 then return err("reset takes no arguments") end
		return { verb = "reset" }
	elseif verb == "set_as" then
		if #w < 3 then return err("set_as needs <who> <key> <value>") end
		local value = trim(rest:sub(#w[1] + 1)) -- after <who>
		value = trim(value:sub(#w[2] + 1))    -- after <key>
		return { verb = "set_as", who = w[1], key = w[2], value = value }
	end
	return err("unknown verb '" .. verbRaw .. "'")
end

-- ---------- Runner ----------
local Runner = {}
Runner.__index = Runner
LiveCmd.Runner = Runner

function Runner.new()
	return setmetatable({
		q = {},                  -- queue of parsed commands (small: table.remove is fine)
		parseErrors = {},
		wait = 0,
		waitFact = nil, waitFactLeft = 0,
		active = {},             -- { mask, left, first }
		stickLeft = 0, sx = 0, sy = 0,
		keys = {},
		setNow = {}, cmdNow = {}, actNow = {},
	}, Runner)
end

-- The queue holds at most this many commands (a runaway file cannot grow it without bound); a line fed while it is
-- full is dropped with an ERROR.
LiveCmd.MAX_QUEUE = 4096

function Runner:feed(line)
	local c, e = LiveCmd.parse_line(line)
	if e then
		self.parseErrors[#self.parseErrors + 1] = e .. " in: " .. trim(line)
	elseif c then
		if #self.q >= LiveCmd.MAX_QUEUE then
			self.parseErrors[#self.parseErrors + 1] = "ERROR queue full (" .. LiveCmd.MAX_QUEUE .. "), dropped: "
				.. trim(line)
		else
			self.q[#self.q + 1] = c
		end
	end
end

local function qempty(self) return #self.q == 0 end

local function qpop(self) return table.remove(self.q, 1) end

function Runner:tick(facts)
	facts = facts or {}
	local out = {
		held = 0, pressed = 0, stick = false, sx = 0, sy = 0,
		commands = self.cmdNow, spawns = {}, echoes = {}, errors = self.parseErrors, sets = self.setNow,
		actions = self.actNow,
	}
	self.parseErrors, self.setNow, self.cmdNow, self.actNow = {}, {}, {}, {}
	local act = out.actions

	if self.waitFact then
		if facts[self.waitFact] then
			self.waitFact = nil
		else
			self.waitFactLeft = self.waitFactLeft - 1
			if self.waitFactLeft <= 0 then
				out.errors[#out.errors + 1] = "ERROR waitfor " .. self.waitFact .. " timed out"
				self.waitFact = nil
			end
		end
	end

	-- Run queued commands unless waiting. A wait blocks from the tick after it is read.
	if self.waitFact then -- luacheck: ignore 542
	elseif self.wait > 0 then
		self.wait = self.wait - 1
	else
		local ranCmd = false -- facts were read before this tick's console lines: a waitfor after one waits a tick
		while not qempty(self) do
			local c = qpop(self)
			local v = c.verb
			if v == "wait" then
				self.wait = c.ticks
				break
			elseif v == "waitfor" then
				if not (facts[c.fact] and not ranCmd) then
					self.waitFact, self.waitFactLeft = c.fact, c.ticks
					break
				end
			elseif v == "set" then
				self.keys[c.key] = c.value
				out.sets[#out.sets + 1] = { c.key, c.value }
				act[#act + 1] = c
			elseif v == "press" or v == "hold" then
				if c.ticks > 0 then self.active[#self.active + 1] = { mask = c.buttons, left = c.ticks, first = true } end
			elseif v == "stick" then
				self.sx, self.sy, self.stickLeft = c.x, c.y, c.ticks
			elseif v == "console" then
				out.commands[#out.commands + 1] = c.text
				act[#act + 1] = c
				ranCmd = true
			elseif v == "spawn" then
				out.spawns[#out.spawns + 1] = c.class
				act[#act + 1] = c
				ranCmd = true
			elseif v == "echo" then
				out.echoes[#out.echoes + 1] = c.text
				act[#act + 1] = c
			elseif v == "reset" then
				-- a reset also ends this runner's own leftovers (presses / stick of an earlier file)
				self.active, self.stickLeft = {}, 0
				act[#act + 1] = c
				ranCmd = true
			elseif v == "set_as" then
				act[#act + 1] = c
			end
		end
	end

	-- Pad state for this tick.
	local keep = {}
	for _, a in ipairs(self.active) do
		out.held = bor(out.held, a.mask)
		if a.first then out.pressed = bor(out.pressed, a.mask) end
		a.first = false
		a.left = a.left - 1
		if a.left > 0 then keep[#keep + 1] = a end
	end
	self.active = keep
	if self.stickLeft > 0 then
		out.stick, out.sx, out.sy = true, self.sx, self.sy
		self.stickLeft = self.stickLeft - 1
	end
	return out
end

-- Set a key now (menus, code): visible at once to key()/flag(), reported in the next tick's `sets`.
function Runner:set(k, v)
	self.keys[k] = v
	self.setNow[#self.setNow + 1] = { k, v }
	self.actNow[#self.actNow + 1] = { verb = "set", key = k, value = v }
end

-- Run a console line on the next tick, NOT behind the queued lines.
function Runner:command(c)
	self.cmdNow[#self.cmdNow + 1] = c
	self.actNow[#self.actNow + 1] = { verb = "console", text = c }
end

function Runner:key(k, def)
	local v = self.keys[k]
	if v == nil then return def end
	return v
end

-- "1", "on", "true", "yes" -> true; missing -> false (GMod features default 0).
function Runner:flag(k)
	local v = self.keys[k]
	if v == nil then return false end
	v = string.upper(v)
	return v == "1" or v == "ON" or v == "TRUE" or v == "YES"
end

function Runner:num(k, def)
	return to_float(self.keys[k]) or def
end

function Runner:idle()
	return qempty(self) and self.wait == 0 and self.waitFact == nil and #self.active == 0 and self.stickLeft == 0
end

return LiveCmd
