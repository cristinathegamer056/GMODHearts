-- core/netend.lua: every net message of the addon ends in 32 spare bits that nobody reads (our notes: Garry's Mod reads 4 bytes at a
-- time and can touch the memory page behind a message). The helper writes them and sends in one call, so nothing can come after them.
local check = require("lib.check")

local function files(dir)
	local out = {}
	local p = io.popen('dir /b /s "' .. dir:gsub("/", "\\") .. '\\*.lua"')
	for l in p:lines() do out[#out + 1] = (l:gsub("\r", "")) end
	p:close()
	return out
end
local SEND = { "Send", "SendToServer", "Broadcast", "SendPVS", "SendPAS", "SendOmit" }
-- the code of a line without its comment; what sends in it
local function raw(line)
	line = line:gsub("%-%-.*$", "")
	for _, n in ipairs(SEND) do if line:find("net%s*%.%s*" .. n .. "%f[%W]") or line:find("net%s*%[%s*[\"']" .. n) then return n end end
end

check.run("no file of the addon sends a net message by itself", function()
	check.eq(raw("	net.SendToServer() -- x"), "SendToServer"); check.eq(raw("net.Start('a'); net.Send(p)"), "Send"); check.eq(raw("-- net.Send(p)"), nil); check.eq(raw("Net.server()"), nil)
	local bad, starts, n = {}, 0, 0
	for _, f in ipairs(files("addon")) do
		n = n + 1
		if not f:find("netend.lua", 1, true) then
			local k, open = 0, nil
			for l in io.lines(f) do
				k = k + 1
				if raw(l) then bad[#bad + 1] = f:match("[^\\]+$") .. ":" .. k .. " net." .. raw(l) end
				local code = l:gsub("%-%-.*$", "")
				if code:find("net%.Start%(") then starts = starts + 1 end
				if code:find("net%s*=%s*net%f[%W]") then bad[#bad + 1] = f:match("[^\\]+$") .. ":" .. k .. " another name for net" end
			end
		end
	end
	check.eq(n > 200, true, "the addon's files: " .. n); check.eq(starts >= 20, true, "messages: " .. starts)
	check.eq(table.concat(bad, ", "), "")
end)

check.run("each way of sending: the spare bits come last, then it goes", function()
	local did
	_G.net = setmetatable({}, { __index = function(_, k) return function(...) did[#did + 1] = k .. "(" .. table.concat({ ... }, ",") .. ")" end end })
	local Net = require("kh2sora.core.netend")
	for call, want in pairs({ to = "Send(p)", all = "Broadcast()", server = "SendToServer()", pvs = "SendPVS(p)" }) do
		did = {}
		net.WriteString("x")
		Net[call](call ~= "all" and call ~= "server" and "p" or nil)
		check.eq(table.concat(did, " "), "WriteString(x) WriteUInt(0,32) " .. want)
	end
	check.eq(Net.BITS, 32)
	_G.net = nil
end)
