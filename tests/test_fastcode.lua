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
		put("GetConVar", function(n) return n == name and cv or nil end)
		local room, think, t, chats, here = 1, {}, 0, {}, false
		local rcv = { GetBool = function() return room == 1 end }
		local rname = server and "kh2sora_test_fastroom_server" or "kh2sora_test_fastroom"
		-- a LuaJIT that finds no place: a run of the small loop costs 40 times its twin's
		local found = false
		j.on, j.off, j.flush, j.status = function(f) if not f then j.is = true end end, function(f) if not f then j.is = false end end, function() end, function() return j.is end
		j.is, j.util = true, { funcbc = function(_, pc) return pc == 2 and 77 or pc == 3 and (found and 81 or 79) or 1 end }
		put("hook", { Add = function(e, n, f) think[e .. n] = f end })
		put("SysTime", function() return t end)
		put("FCVAR_NONE", 0); put("color_white", 1); put("Color", function() return 2 end)
		put("LocalPlayer", function() return here end); put("IsValid", function(e) return e end)
		put("chat", { AddText = function(...) chats[#chats + 1] = table.concat({ ... }, " ") end })
		put("CreateConVar", function(n, d) check.eq(server, true); check.eq(n, rname); check.eq(d, "1") return rcv end)
		put("CreateClientConVar", function(n, d, save)
			check.eq(server, false)
			if n == rname then check.eq(d, "1"); check.eq(save, false) return rcv end
			made[#made + 1] = { n, d, save } return cv
		end)
		local function load() assert(loadfile("addon/kh2sora/lua/kh2sora/sh_fastcode.lua"))() end
		load()
		check.eq(table.concat(said, "|"), UP); check.eq(#logs, 1); check.eq(logs[1]:find("JIT " .. (server and "server" or "client") .. " room for fast code: raised", 1, true) ~= nil, true)
		if server then check.eq(#made, 0) else check.eq(made[1][1], name); check.eq(made[1][2], "1"); check.eq(made[1][3], true, "saved") end
		load(); check.eq(#said, 1, "loaded again: not set again"); check.eq(#logs, 1)
		cbs[name](name, "1", "0"); check.eq(said[2], OWN); check.eq(#logs, 2)
		cbs[name](name, "0", "1"); check.eq(said[3], UP)
		-- no place for the code: the compiler goes off, one log line, the player on the client told once, when they are there
		local raised, step = #said, think.Thinkkh2sora_fastroom
		local R = KH2Sora.FastRoom
		R.plain, R.run = function() t = t + 1e-6 end, function() t = t + 40e-6 end
		local function go(n) for _ = 1, n do t = t + 1 / 60 step() end end
		go(300)
		check.eq(j.is, false); check.eq(#logs, 4); check.eq(logs[4]:find("JIT " .. (server and "server" or "client") .. " place for fast code: none", 1, true) ~= nil, true, logs[4])
		check.eq(#chats, 0); here = true
		go(50)
		check.eq(#chats, server and 0 or 1)
		if not server then check.eq(chats[1]:find("may run slower", 1, true) ~= nil, true) end
		room = 0; step(); check.eq(j.is, true, "switched off: the compiler is back")
		load(); check.eq(#logs, 4, "loaded again")
		-- found again before the player could be told: nothing is told
		KH2Sora.FastRoom, KH2Sora.FastRoomTell, room, here, chats[1] = nil, nil, 1, false, nil
		load(); step = think.Thinkkh2sora_fastroom
		R = KH2Sora.FastRoom; R.plain, R.run = function() t = t + 1e-6 end, function() t = t + 40e-6 end
		go(300); check.eq(#logs, 5); found = true; go(60 * 31); here = true; go(60)
		check.eq(logs[6]:find("one again", 1, true) ~= nil, true, logs[6]); check.eq(j.is, true); check.eq(#chats, 0); check.eq(#said, raised, "LuaJIT's numbers are not touched")
		-- switched off before it was said: nothing either
		found, here = false, false; go(300); check.eq(j.is, false); check.eq(#logs, 7)
		room = 0; go(2); here = true; go(2); check.eq(#chats, 0); check.eq(j.is, true)
		room, logs[7] = 1, nil
		-- not compiled, but not for want of a place: one line with the numbers
		KH2Sora.FastRoom = nil; load(); step, R = think.Thinkkh2sora_fastroom, KH2Sora.FastRoom
		R.plain, R.run = function() t = t + 1e-6 end, function() t = t + 1e-6 end
		go(1200); check.eq(#logs, 7); check.eq(logs[7]:find("loop not compiled, cause not sure, 0 of 40 runs dear, twin 1.0 us", 1, true) ~= nil, true, logs[7])
		logs[7] = nil
		KH2Sora.FastRoom, j.util = nil, nil
		load(); check.eq(logs[7]:find("not looked at", 1, true) ~= nil, true, logs[7])
		for n = #said, raised + 1, -1 do said[n] = nil end
		for n = #logs, 4, -1 do logs[n] = nil end
		KH2Sora.FastCode, value = nil, 0
		load(); check.eq(#said, 3, "off from the start"); check.eq(logs[4]:find("switched off", 1, true) ~= nil, true)
		for i = #old, 1, -1 do _G[old[i][1]] = old[i][2] end
	end)
end

check.run("it is the first thing loaded after the log, on both sides, and sent to clients", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"):gsub("\r", ""); f:close()
	check.eq(init:find('include("kh2sora/sh_log.lua")\ninclude("kh2sora/sh_fastcode.lua")', 1, true) ~= nil, true)
	check.eq(init:find('AddCSLuaFile("kh2sora/sh_fastcode.lua")', 1, true) ~= nil and init:find('AddCSLuaFile("kh2sora/core/fastcode.lua")', 1, true) ~= nil and init:find('AddCSLuaFile("kh2sora/core/fastroom.lua")', 1, true) ~= nil, true)
end)
