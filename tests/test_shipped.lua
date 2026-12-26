-- Every file a client file includes must be sent to the clients (AddCSLuaFile in autorun/kh2sora_init.lua), its own includes too: a missing line breaks
-- every remote client and is not seen in singleplayer or on a listen host.
local check = require("lib.check")
local LUA = "addon/kh2sora/lua/"
local function slurp(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
check.run("cl_boss*.lua, cl_camera.lua, cl_sound.lua and what they include are shipped", function()
	local init, seen, n = slurp(LUA .. "autorun/kh2sora_init.lua"), {}, 0
	local function walk(p, from)
		if seen[p] then return end
		seen[p], n = true, n + 1
		check.eq(init:find('AddCSLuaFile("' .. p .. '")', 1, true) ~= nil, true, p .. " (included by " .. from .. ")")
		local s = assert(slurp(LUA .. p), p):gsub("%-%-[^\r\n]*", "")
		for q in s:gmatch('include%("(kh2sora/[%w_/]+%.lua)"%)') do walk(q, p) end
	end
	for _, f in ipairs({ "cl_boss", "cl_bossfx", "cl_bosssnd", "cl_bosshud", "cl_camera", "cl_sound", "cl_lockmark", "cl_welcome" }) do walk("kh2sora/" .. f .. ".lua", "the test") end
	check.eq(n > 20, true)
end)
