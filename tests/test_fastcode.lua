-- core/fastcode.lua and sh_fastcode.lua: more room for LuaJIT's compiled code, once, with a way back
local check = require("lib.check")
local Fast = require("kh2sora.core.fastcode")

local function rig(o)
	local said = {}
	local j = { arch = "x64", opt = { start = function(...) said[#said + 1] = table.concat({ ... }, " ") end } }
	for k, v in pairs(o or {}) do j[k] = v end
	return j, said
end
local UP = "maxtrace=" .. Fast.TRACES .. " maxmcode=" .. Fast.KB
local OWN = "maxtrace=1000 maxmcode=512"

check.run("on: raised once; off: back to LuaJIT's own; the same again: nothing", function()
	local j, said = rig()
	local F = Fast.new(j)
	check.eq(Fast.set(F, true):find("^raised to") ~= nil, true); check.eq(Fast.set(F, true), nil)
	check.eq(table.concat(said, "|"), UP)
	check.eq(Fast.set(F, false):find("^back to LuaJIT's own 1000 pieces, 512 KB") ~= nil, true); check.eq(Fast.set(F, false), nil)
	Fast.set(F, true)
	check.eq(table.concat(said, "|"), UP .. "|" .. OWN .. "|" .. UP)
	check.eq(Fast.TRACES >= 1000 and Fast.KB >= 512, true, "never less than LuaJIT's own")
end)

check.run("off from the start: LuaJIT is not touched at all (another addon may have set it)", function()
	local j, said = rig()
	local F = Fast.new(j)
	check.eq(Fast.set(F, false), "as LuaJIT has it: switched off"); check.eq(#said, 0)
	Fast.set(F, true); check.eq(#said, 1)
end)

check.run("32 bits, no jit.opt, no jit: said, nothing done, on or off", function()
	for what, j in pairs({ ["64-bit"] = (rig({ arch = "x86" })), ["jit.opt.start"] = (rig({ opt = false })), ["opt.start"] = (rig({ opt = {} })) }) do
		local F = Fast.new(j)
		check.eq(Fast.set(F, true):find(what, 1, true) ~= nil, true, what); check.eq(Fast.set(F, true), nil)
		Fast.set(F, false)
	end
	local x86, said = rig({ arch = "x86" })
	Fast.set(Fast.new(x86), true); check.eq(#said, 0)
	check.eq(Fast.set(Fast.new(nil), true), "as LuaJIT has it: no LuaJIT")
end)

check.run("a number it does not take: both are put back, said, not tried again by itself", function()
	local j, said = rig()
	j.opt.start = function(a, b) said[#said + 1] = a .. " " .. b if a ~= "maxtrace=1000" then error("bad option") end end
	local F = Fast.new(j)
	check.eq(Fast.set(F, true):find("bad option", 1, true) ~= nil, true)
	check.eq(table.concat(said, "|"), UP .. "|" .. OWN)
	check.eq(Fast.set(F, false), nil); check.eq(#said, 2)
end)

check.run("the watch: thrown away again and again is said once; now and then, a slow PC or the map's start are not", function()
	local function series(secs, us) -- us(i) = what the loop takes at look i -> looks until it is said | nil
		local at, take = 0, 0
		local W = Fast.watch(function() at = at + take take = 0 return at end)
		local loop = W.loop
		check.eq(loop(10) > 1, true)
		local i = 0
		W.loop = function(n) check.eq(n, 400) take = us(i) * 1e-6 return 0 end
		local first
		for k = 1, secs do i = k if Fast.look(W) then check.eq(first, nil, "once") first = k end end
		return first
	end
	check.eq(series(600, function() return 1 end), nil)
	check.eq(series(600, function(i) return i % 10 == 0 and 40 or 1 end), nil, "now and then")
	check.eq(series(600, function(i) return i <= Fast.QUIET and 40 or 1 end), nil, "while the map loads")
	check.eq(series(600, function() return 3 end), nil, "a PC three times as slow")
	local n = series(600, function(i) return i % 2 == 0 and 40 or 1 end)
	check.eq(n ~= nil and n > Fast.QUIET and n <= Fast.QUIET + 60, true)
	check.eq(series(600, function() return 11 end) ~= nil, true, "never compiled at all")
	check.eq(series(600, function(i) return i > 300 and i % 2 == 0 and 40 or 1 end) > 300, true, "later on")
end)

for _, server in ipairs({ false, true }) do
	check.run("the glue, " .. (server and "server" or "client"), function()
		local old, cbs, logs = {}, {}, {}
		local function put(k, v) old[#old + 1] = { k, rawget(_G, k) } _G[k] = v end
		local j, said = rig()
		local value, made = 1, {}
		local name = server and "kh2sora_fast_code_server" or "kh2sora_fast_code"
		put("SERVER", server); put("CLIENT", not server); put("jit", j)
		put("include", function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end)
		put("KH2Sora", { Log = function(...) logs[#logs + 1] = string.format(...) end })
		put("cvars", { AddChangeCallback = function(n, f) cbs[n] = f end })
		local cv = { GetBool = function() return value == 1 end }
		local tools = false
		put("GetConVar", function(n) return n == name and cv or n == "kh2sora_debug_tools" and { GetBool = function() return tools end } or nil end)
		local ticks, t = {}, 0
		put("timer", { Create = function(n, _, _, f) ticks[n] = f end, Remove = function(n) ticks[n] = nil end })
		put("SysTime", function() t = t + 40e-6 return t end) -- (every look slow)
		put("CreateClientConVar", function(n, d, save) made[#made + 1] = { n, d, save } return cv end)
		local function load() assert(loadfile("addon/kh2sora/lua/kh2sora/sh_fastcode.lua"))() end
		load()
		check.eq(table.concat(said, "|"), UP); check.eq(#logs, 1); check.eq(logs[1]:find("JIT " .. (server and "server" or "client") .. " room for fast code: raised", 1, true) ~= nil, true)
		if server then check.eq(#made, 0) else check.eq(made[1][1], name); check.eq(made[1][2], "1"); check.eq(made[1][3], true, "saved") end
		load(); check.eq(#said, 1, "loaded again: not set again"); check.eq(#logs, 1)
		cbs[name](name, "1", "0"); check.eq(said[2], OWN); check.eq(#logs, 2)
		cbs[name](name, "0", "1"); check.eq(said[3], UP)
		local had = #logs
		for _ = 1, 200 do if ticks.kh2sora_fastcode then ticks.kh2sora_fastcode() end end
		check.eq(#logs, had, "a player is told nothing"); check.eq(ticks.kh2sora_fastcode, nil)
		tools = true; load()
		for _ = 1, 200 do if ticks.kh2sora_fastcode then ticks.kh2sora_fastcode() end end
		check.eq(#logs, had + 1, "said once"); check.eq(logs[#logs]:find("timed loop slow in 20 of 60", 1, true) ~= nil, true, logs[#logs]); check.eq(ticks.kh2sora_fastcode, nil)
		logs[#logs] = nil
		KH2Sora.FastCode, value = nil, 0
		load(); check.eq(#said, 3, "off from the start"); check.eq(logs[4]:find("switched off", 1, true) ~= nil, true)
		for i = #old, 1, -1 do _G[old[i][1]] = old[i][2] end
	end)
end

check.run("it is the first thing loaded after the log, on both sides, and sent to clients", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"):gsub("\r", ""); f:close()
	check.eq(init:find('include("kh2sora/sh_log.lua")\ninclude("kh2sora/sh_fastcode.lua")', 1, true) ~= nil, true)
	check.eq(init:find('AddCSLuaFile("kh2sora/sh_fastcode.lua")', 1, true) ~= nil and init:find('AddCSLuaFile("kh2sora/core/fastcode.lua")', 1, true) ~= nil, true)
end)
