-- A stand-in for a game copy (tools/tests/RunLive.Tests.ps1): the real live reader and command queue
-- (core/live_run.lua, live_policy.lua, live_cmd.lua) on real files, with a chosen time between two looks at live.txt
-- (a busy PC). Writes live_echo.txt like sv_live.lua. Run: luajit fake_live_game.lua <lua dir> <data dir> <run id>
-- <stall ms> <seconds to live>
local luaDir, data, id, stall, life = arg[1], arg[2], arg[3], tonumber(arg[4]), tonumber(arg[5])
local ffi = require("ffi")
ffi.cdef("void Sleep(unsigned long ms);")
local function core(n) return dofile(luaDir .. "/kh2sora/core/" .. n .. ".lua") end
local LiveCmd, Policy, LiveRun = core("live_cmd"), core("live_policy"), core("live_run")

local PATH, ECHO = data .. "/live.txt", data .. "/live_echo.txt"
local FS = {
	size = function()
		local f = io.open(PATH, "rb")
		if not f then return nil end
		local n = f:seek("end")
		f:close()
		return n
	end,
	read = function(off, len)
		local f = io.open(PATH, "rb")
		if not f then return "" end
		f:seek("set", off)
		local d = f:read(len) or ""
		f:close()
		return d
	end,
}
local tick = 0
local function echo(kind, text)
	local f
	while not f do -- Run-Live.ps1 may be reading it
		f = io.open(ECHO, "ab")
		if not f then ffi.C.Sleep(1) end
	end
	f:write(LiveRun.echo_line(tick, kind, text))
	f:close()
end

local reader = LiveRun.Reader.new(FS, Policy.split, id, Policy.MAX_READ)
local runner, busy = LiveCmd.Runner.new(), false
for _ = 1, math.ceil(life * 1000 / stall) do
	for _, line in ipairs((reader:poll())) do
		runner:feed(line)
		busy = true
	end
	for _ = 1, 200 do
		tick = tick + 1
		local out = runner:tick({ player = true })
		for _, e in ipairs(out.errors) do echo("ERROR", (e:gsub("^ERROR ", ""))) end
		for _, a in ipairs(out.actions) do
			local log = a.verb == "echo" and os.getenv("FAKE_LOG") and a.text:match("^LOG (.*)") -- "echo LOG x": x to console.log
			if a.verb == "echo" and os.getenv("FAKE_LOG") then -- every echo is in console.log too, as sv_live.lua does it
				local f = assert(io.open(os.getenv("FAKE_LOG"), "ab"))
				f:write(log or "kh2sora: ECHO " .. a.text, "\n")
				f:close()
			end
			if a.verb == "echo" then echo("ECHO", a.text) elseif a.verb == "reset" then echo("RESET", "npcs=0") end
		end
		if busy and runner:idle() then
			busy = false
			echo("IDLE", "queue empty")
		end
	end
	ffi.C.Sleep(stall)
end
