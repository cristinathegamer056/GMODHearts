-- Tests for core/live_run.lua: run id parsing and the Reader that sv_live.lua polls (fake file system). An earlier
-- run's commands must never be replayed; a half-written line never runs.
local check = require("lib.check")
local R = require("kh2sora.core.live_run")
local Policy = require("kh2sora.core.live_policy")

-- fake file: fs.data = string | nil
local function newfs(data)
	local fs = { data = data }
	function fs.size() return fs.data and #fs.data or nil end
	function fs.read(off, len) return fs.data and fs.data:sub(off + 1, off + len) or "" end
	return fs
end
local function reader(fs, id) return R.Reader.new(fs, Policy.split, id, 65536) end
local function join(t)
	local o = {}
	for i, v in ipairs(t) do o[i] = (v:gsub("\r$", "")) end
	return table.concat(o, "|")
end
local function has(notes, pat)
	for _, n in ipairs(notes) do if n:find(pat) then return true end end
	return false
end

check.run("seed dedicated: only '1 <id> dedicated' allows a dedicated server (tools\\Start-Srcds.ps1 -Live)", function()
	check.eq(R.seed_dedicated("1 abc123 dedicated"), true)
	check.eq(R.seed_dedicated("1 abc123 dedicated\r\n"), true)
	check.eq(R.seed_dedicated("1 abc123"), false)
	check.eq(R.seed_dedicated("1 abc123 dedicatedx"), false)
	check.eq(R.seed_dedicated("0 abc123 dedicated"), false)
	check.eq(R.seed_dedicated("1 dedicated"), false)
	check.eq(R.seed_dedicated(nil), false)
	check.eq(R.parse_seed("1 abc123 dedicated"), "abc123")
end)

check.run("console route: dedicated server runs its own kh2sora_dbg_* commands itself, the rest on the host's client", function()
	local srv = { kh2sora_dbg_tp = true, kh2sora_dbg_put = true, kh2sora_become = true }
	check.eq(R.console_route("kh2sora_dbg_tp 1 2 3", false, srv), "host")       -- listen / single player: unchanged
	check.eq(R.console_route("kh2sora_dbg_tp 1 2 3", true, srv), "server")
	check.eq(R.console_route("kh2sora_dbg_put human2 160", true, srv), "server")
	check.eq(R.console_route("kh2sora_dbg_wp_calib", true, srv), "host")       -- client-only debug command
	check.eq(R.console_route("kh2sora_become 1", true, srv), "host")           -- a player's own command
	check.eq(R.console_route("+attack", true, srv), "host")
	check.eq(R.console_route("kill", true, srv), "host")
	check.eq(R.console_route("", true, srv), "host")
end)

check.run("seed: '1 <id>' gives the id, '1' / '0 x' / junk none", function()
	check.eq(R.parse_seed("1 abc123def456"), "abc123def456")
	check.eq(R.parse_seed("1 abc123\r\n"), "abc123")
	check.eq(R.parse_seed("1"), nil)
	check.eq(R.parse_seed("0 abc"), nil)
	check.eq(R.parse_seed(nil), nil)
end)

check.run("seed_text: the seed kh2sora_dbg_maprestart writes reads back as the same run (live goes on after the reload)", function()
	check.eq(R.parse_seed(R.seed_text("abc123", false)), "abc123")
	check.eq(R.seed_dedicated(R.seed_text("abc123", false)), false)
	check.eq(R.parse_seed(R.seed_text("abc123", true)), "abc123")
	check.eq(R.seed_dedicated(R.seed_text("abc123", true)), true)
	check.eq(R.seed_text(nil, true), nil, "no run id: live stays off after the reload")
end)

check.run("header: only a complete first line '#run <id>' counts (LF or CRLF)", function()
	check.eq(R.parse_header("#run abc123\r\nset a b\r\n"), "abc123")
	check.eq(R.parse_header("#run abc123\nx"), "abc123")
	check.eq(R.parse_header("#run abc123"), nil)       -- not finished
	check.eq(R.parse_header("#run abc"), nil)
	check.eq(R.parse_header("set a b\n#run abc123\n"), nil)
	check.eq(R.parse_header(""), nil)
	check.eq(R.header("x1"), "#run x1")
end)

check.run("check_header: wait while the first line is unfinished", function()
	check.eq(R.check_header("#run ab", 7), "wait")
	check.eq(R.check_header("#run abc\r\n", 10), "abc")
	check.eq(R.check_header("console kill\r\n", 14), nil)
	check.eq(R.check_header(("x"):rep(128), 500), nil) -- long first line, not a header
end)

check.run("whole_end: just after the last newline", function()
	check.eq(R.whole_end(newfs("a\nb\nhalf"), 8), 4)
	check.eq(R.whole_end(newfs("a\r\nb\r\n"), 6), 6)
	check.eq(R.whole_end(newfs("unfinished"), 10), 0)
	check.eq(R.whole_end(newfs(""), 0), 0)
end)

check.run("reader: fresh run file, commands appended after launch run once, CRLF", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	local l, n = r:poll()
	check.eq(#l, 0); check.eq(#n, 0)
	fs.data = fs.data .. "echo one\r\necho two\r\n"
	l = r:poll()
	check.eq(join(l), "echo one|echo two")
	l = r:poll()
	check.eq(#l, 0)
end)

check.run("reader: old content at load is skipped (restart of the game)", function()
	local fs = newfs("#run aaa\r\necho OLD\r\n")
	local r = reader(fs, "aaa")
	check.eq(#r:poll(), 0)
	fs.data = fs.data .. "echo new\r\n"
	check.eq(join((r:poll())), "echo new")
end)

check.run("reader: a half-written line is not run until its newline arrives", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	r:poll()
	fs.data = fs.data .. "echo ha"
	check.eq(#r:poll(), 0)
	fs.data = fs.data .. "lf\r\n"
	check.eq(join((r:poll())), "echo half")
end)

check.run("reader: replaced by a LONGER foreign file before the first command (empty-head case) replays nothing", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	-- no poll yet / header not yet captured: the file is swapped for a longer one of an earlier run
	fs.data = "#run old\r\necho REPLAY1\r\necho REPLAY2\r\necho REPLAY3\r\n"
	local l, n = r:poll()
	check.eq(#l, 0)
	check.eq(has(n, "not this run's file"), true)
	fs.data = fs.data .. "echo later\r\n"
	check.eq(join((r:poll())), "echo later")
end)

check.run("reader: same, after an earlier poll found the file empty-handed (head still empty)", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	r:poll(); r:poll()
	fs.data = "#run zzz\r\necho REPLAY1\r\necho REPLAY2\r\n"
	local l = r:poll()
	check.eq(#l, 0)
end)

check.run("reader: replaced by a longer foreign file AFTER commands ran: head differs, skipped, no replay", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	fs.data = fs.data .. "echo A\r\n"
	check.eq(join((r:poll())), "echo A")
	fs.data = "#run old\r\necho R1\r\necho R2\r\necho R3\r\necho R4\r\n"
	local l, n = r:poll()
	check.eq(#l, 0)
	check.eq(has(n, "truncated or recreated, not this run's file"), true)
end)

check.run("reader: truncated / deleted and recreated with this run's header: read from byte 0, new lines only", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	fs.data = fs.data .. "echo A\r\necho B\r\n"
	r:poll()
	fs.data = nil
	check.eq(#r:poll(), 0)
	fs.data = "#run aaa\r\necho C\r\n"
	local l, n = r:poll()
	check.eq(join(l), "echo C")
	check.eq(has(n, "reading from byte 0"), true)
	fs.data = ""         -- truncated to nothing
	check.eq(#r:poll(), 0)
	fs.data = "#run aaa\r\n"
	check.eq(#r:poll(), 0)
	fs.data = fs.data .. "echo D\r\n"
	check.eq(join((r:poll())), "echo D")
end)

check.run("reader: recreated headerless (hand-written) file is skipped to its last whole line, later lines run", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	fs.data = "echo H1\r\necho H2\r\nechoX"
	local l = r:poll()
	check.eq(#l, 0)
	fs.data = fs.data .. "\r\necho H3\r\n"   -- the half line "echoX" was skipped past its start; its rest is a line
	l = r:poll()
	check.eq(join(l), "echoX|echo H3") -- the unfinished last line is read whole once finished
end)

check.run("reader: header still unfinished -> wait, then decide", function()
	local fs = newfs("")
	local r = reader(fs, "aaa")
	r:restart("gone")
	fs.data = "#run aa"
	check.eq(#r:poll(), 0)
	fs.data = "#run aaa\r\necho X\r\n"
	check.eq(join((r:poll())), "echo X")
end)

check.run("reader: no run id known (old seed) never replays anything", function()
	local fs = newfs("#run aaa\r\necho OLD\r\n")
	local r = reader(fs, nil)
	check.eq(#r:poll(), 0)
	fs.data = "#run aaa\r\necho OLD\r\necho OLD2\r\n"
	check.eq(join((r:poll())), "echo OLD2") -- appended after the skip: new
end)

check.run("reader gate: follow_end clears a pending restart and skips what was written while off", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	r:poll()
	fs.data = nil
	r:poll()                                  -- pending "gone"
	check.eq(r.pending ~= nil, true)
	fs.data = "#run aaa\r\necho WHILE_OFF\r\n"
	r:follow_end()
	check.eq(r.pending, nil)
	check.eq(#r:poll(), 0)                    -- header is this run's: trusted, offset stays at the end
	fs.data = fs.data .. "echo ON\r\n"
	check.eq(join((r:poll())), "echo ON")
end)

check.run("reader gate: follow_end then a foreign swap while off is still skipped", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	r:poll()
	r:follow_end()
	fs.data = "#run old\r\necho R1\r\necho R2\r\n"
	check.eq(#r:poll(), 0)
end)

check.run("reader: a line over the cap does not stall (policy split still used)", function()
	local fs = newfs("#run aaa\r\n")
	local r = reader(fs, "aaa")
	r:poll()
	fs.data = fs.data .. "echo ok\r\n"
	check.eq(join((r:poll())), "echo ok")
end)

check.run("sv_live.lua compiles (GMod-only file: syntax only)", function()
	local f, err = loadfile("addon/kh2sora/lua/kh2sora/sv_live.lua")
	check.eq(err, nil)
	check.eq(type(f), "function")
end)

-- ---- testtools ----
check.run("resolve_who: host, humanN, UserID; unknown = nil", function()
	local h = { { userid = 2 }, { userid = 5 }, { userid = 9 } }
	check.eq(R.resolve_who("host", h), 1)
	check.eq(R.resolve_who("human2", h), 2)
	check.eq(R.resolve_who("human3", h), 3)
	check.eq(R.resolve_who("human4", h), nil)
	check.eq(R.resolve_who("9", h), 3)
	check.eq(R.resolve_who("7", h), nil)
	check.eq(R.resolve_who("bot1", h), nil)
	check.eq(R.resolve_who("host", {}), nil)
end)

check.run("reset_kind: only what was made after the map loaded (NPCs, props, boxes) and bots", function()
	check.eq(R.reset_kind({ class = "npc_citizen", npc = true }), "npc")
	check.eq(R.reset_kind({ class = "npc_zombie", npc = true, map = true }), nil)
	check.eq(R.reset_kind({ class = "kh2sora_debug_nextbot", nextbot = true }), "npc")
	check.eq(R.reset_kind({ class = "prop_physics" }), "prop")
	check.eq(R.reset_kind({ class = "prop_physics_multiplayer" }), "prop")
	check.eq(R.reset_kind({ class = "prop_ragdoll" }), "prop")
	check.eq(R.reset_kind({ class = "prop_physics", map = true }), nil)
	check.eq(R.reset_kind({ class = "kh2sora_debug_box" }), "box")
	check.eq(R.reset_kind({ bot = true }), "bot")
	check.eq(R.reset_kind({ class = "weapon_kh2_keyblade" }), nil)
	check.eq(R.reset_kind({ class = "prop_dynamic" }), nil)
	check.eq(R.reset_kind({ class = "func_door", map = true }), nil)
end)

check.run("echo_line: '<tick> <kind> <text>', one line", function()
	check.eq(R.echo_line(1234, "ECHO", "SHOT f1 hold"), "1234 ECHO SHOT f1 hold\n")
	check.eq(R.echo_line(7, "ERROR", "a\r\nb"), "7 ERROR a b\n")
end)

-- live run of 2026-12-15 (genload session 2): while Send-Live appends, the size is known but the file can not be opened:
-- read() gives "" and the reader took that for a replaced file ("skipped to byte 0"), then replayed the whole run
check.run("a file that is locked for a moment (size known, nothing read) is not a replaced file: nothing is replayed", function()
	local fs = newfs("#run abc123\nset a 1\n")
	local real, locked = fs.read, false
	function fs.read(off, len) if locked then return "" end return real(off, len) end
	local r = reader(fs, "abc123")
	fs.data = fs.data .. "set b 1\n"
	check.eq(join((r:poll())), "set b 1")
	locked = true
	fs.data = fs.data .. "set c 1\n"
	local lines, notes = r:poll()
	check.eq(#lines, 0); check.eq(#notes, 0)
	locked = false
	lines, notes = r:poll()
	check.eq(join(lines), "set c 1", "only the new line")
	check.eq(#notes, 0)
end)

check.run("a file locked while the reader starts or is off: what is in it already never runs", function()
	local fs = newfs("#run abc123\nset a 1\n")
	local real, locked = fs.read, true
	function fs.read(off, len) if locked then return "" end return real(off, len) end
	local r = reader(fs, "abc123")
	locked = false
	check.eq(#(r:poll()), 0, "start")
	locked = true; r:follow_end(); locked = false
	check.eq(#(r:poll()), 0, "follow_end")
	fs.data = fs.data .. "set b 1\n"
	check.eq(join((r:poll())), "set b 1")
end)
