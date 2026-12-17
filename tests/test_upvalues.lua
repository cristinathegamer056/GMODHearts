-- Every Lua file of the addon compiles under LuaJIT, and no function comes near its limit of 60 upvalues (outer locals a
-- function uses; one more = "function at line N has more than 60 upvalues": the whole file does not load). A merge of two
-- branches can pass 60 without a conflict, and no other test loads the glue files (sh_move.lua needs GMod).
-- Over LIMIT: put the new local into a table the function already uses (sh_move.lua: CV for ConVars; core/loco.lua: PRE for
-- the helpers of pre()), not into a file-level local. KH2SORA_UPVALUES=<n> prints the n highest functions.
-- From WARN on: a "WARN" line, no failure (RunLuaTests.ps1 repeats it under RESULT): make room before the next merge.
local check = require("lib.check")
local jutil = require("jit.util")

local LIMIT, WARN = 55, 50
local ROOT = "addon/kh2sora/lua"

local function readAll(path)
	local f = assert(io.open(path, "rb"), path)
	local s = f:read("*a")
	f:close()
	return s
end

local function files()
	local t = {}
	local p = assert(io.popen('dir /b /s "' .. ROOT:gsub("/", "\\") .. '\\*.lua"'))
	for l in p:lines() do t[#t + 1] = (l:gsub("[\r\n]", ""):gsub("\\", "/")) end
	p:close()
	table.sort(t)
	return t
end

-- all functions of a compiled chunk -> { { n = upvalues, line = linedefined } } (the chunk itself is line 0)
local function protos(fn, out)
	local i = jutil.funcinfo(fn)
	out[#out + 1] = { n = i.upvalues, line = i.linedefined }
	if i.children then
		for k = -1, -i.gcconsts, -1 do
			local c = jutil.funck(fn, k)
			if type(c) == "proto" then protos(c, out) end
		end
	end
	return out
end

local function scan(src, name)
	local fn, err = loadstring(src, "@" .. name)
	if not fn then return nil, err end
	return protos(fn, {})
end

-- the source line that begins the function: its name (or the hook.Add it is given to)
local function title(src, line)
	local n = 0
	for l in (src .. "\n"):gmatch("(.-)\r?\n") do
		n = n + 1
		if n == line then return (l:gsub("^%s+", ""):sub(1, 90)) end
	end
	return "?"
end

local function upvalueSource(n)
	local t = {}
	for i = 1, n do t[#t + 1] = "local v" .. i .. " = " .. i end
	t[#t + 1] = "local function many()"
	t[#t + 1] = "local s = 0"
	for i = 1, n do t[#t + 1] = "s = s + v" .. i end
	t[#t + 1] = "return s end return many"
	return table.concat(t, "\n")
end

check.run("the counter: 60 outer locals = 60 upvalues, 61 do not compile", function()
	local most = 0
	for _, p in ipairs(assert(scan(upvalueSource(60), "made_up"))) do most = math.max(most, p.n) end
	check.eq(most, 60)
	local t, err = scan(upvalueSource(61), "made_up")
	check.eq(t, nil)
	check.eq(tostring(err):find("upvalues", 1, true) ~= nil, true, tostring(err))
end)

local all, list = {}, files()

-- sorted list -> the lines of the functions over LIMIT, and of those from WARN on that still pass
local function sortOut(ps)
	local bad, near = {}, {}
	for _, p in ipairs(ps) do
		local s = string.format("%d upvalues: %s:%d  %s", p.n, p.file, p.line, p.name)
		if p.n > LIMIT then bad[#bad + 1] = s elseif p.n >= WARN then near[#near + 1] = s end
	end
	return bad, near
end

check.run("49 upvalues: nothing; 50..55: a warning; 56: a failure", function()
	local function p(n) return { n = n, file = "f", line = 1, name = "x" } end
	local bad, near = sortOut({ p(56), p(55), p(50), p(49) })
	check.eq(#bad, 1)
	check.eq(bad[1]:sub(1, 2), "56")
	check.eq(#near, 2)
	check.eq(near[1]:sub(1, 2) .. near[2]:sub(1, 2), "5550")
end)

check.run("every addon Lua file compiles", function()
	check.eq(#list > 50, true, "files found: " .. #list)
	local bad, move = {}, false
	for _, path in ipairs(list) do
		local src = readAll(path)
		local short = path:match("/lua/(.+)$") or path
		move = move or short == "kh2sora/sh_move.lua"
		local t, err = scan(src, short)
		if not t then
			bad[#bad + 1] = tostring(err)
		else
			for _, p in ipairs(t) do
				p.file, p.name = short, p.line > 0 and title(src, p.line) or "(file)"
				all[#all + 1] = p
			end
		end
	end
	check.eq(table.concat(bad, "\n"), "")
	check.eq(move, true, "sh_move.lua was scanned")
end)

check.run("no function uses more than " .. LIMIT .. " upvalues (LuaJIT's limit is 60)", function()
	table.sort(all, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		if a.file ~= b.file then return a.file < b.file end
		return a.line < b.line
	end)
	for i = 1, math.min(#all, tonumber(os.getenv("KH2SORA_UPVALUES") or "") or 1) do
		local p = all[i]
		print(string.format("  %d upvalues: %s:%d  %s", p.n, p.file, p.line, p.name))
	end
	local bad, near = sortOut(all)
	for _, s in ipairs(near) do print("WARN " .. s .. "  (fails above " .. LIMIT .. ")") end
	check.eq(table.concat(bad, "\n"), "")
end)

-- locoroom work: 43 -> 32 (PRE), so that the release branches' 19 more fit
check.run("core/loco.lua: pre() takes its helpers from the PRE table", function()
	local n, names = nil, { "drive_queue", "set_form", "limits_of", "stats_of", "wall_combo", "hurt_takes", "guard_can_start",
		"guard_start", "root_of", "spin_rewind", "swing_air", "snap_start" }
	for _, p in ipairs(all) do
		if p.file == "kh2sora/core/loco.lua" and p.name:find("^local function pre%(") then n = p.n end
	end
	check.eq(n ~= nil, true, "pre() found")
	local body = readAll(ROOT .. "/kh2sora/core/loco.lua"):match("\nlocal function pre%(.-\nend\r?\n")
	for _, h in ipairs(names) do
		for before in body:gmatch("([^\n]*)%f[%w_]" .. h .. "%(") do
			check.eq(before:sub(-4) == "PRE." or before:find("--", 1, true) ~= nil, true, h .. " called without PRE")
		end
	end
end)
