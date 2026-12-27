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
	for _, f in ipairs({ "cl_boss", "cl_bossfx", "cl_bosssnd", "cl_bosshud", "cl_camera", "cl_sound", "cl_lockmark", "cl_welcome", "cl_menu", "cl_setmenu", "cl_abilmenu", "cl_items" }) do walk("kh2sora/" .. f .. ".lua", "the test") end
	check.eq(n > 20, true)
end)

-- core/mobcap.lua was the one of 1ea68843 that never went out: the whole settings screen was gone for whoever joined somebody else's game (audit 2026-12-26)
check.run("whatever runs on a client (all cl_ and sh_ files of the start file, entities, weapons) and all that it includes, by whatever name it asks for it, is shipped", function()
	local init = slurp(LUA .. "autorun/kh2sora_init.lua"):gsub("%-%-[^\r\n]*", "")
	local sent, seen, n, lack = {}, {}, 0, {}
	for p in init:gmatch('AddCSLuaFile%("([%w_/]+%.lua)"%)') do sent[p] = true end
	local function walk(p, from, own)
		if seen[p] then return end
		seen[p], n = true, n + 1
		local s = slurp(LUA .. p)
		if not s then return end -- (a player's own table: gen/)
		if not own and not sent[p] then lack[#lack + 1] = p .. " (asked for by " .. from .. ")" end
		for q in s:gsub("%-%-[^\r\n]*", ""):gmatch('%f[%w_][%a_][%w_]*%(%s*"(kh2sora/[%w_/]+%.lua)"') do walk(q, p) end
	end
	for p in init:gmatch('include%("(kh2sora/[%w_/]+%.lua)"%)') do if p:match("/cl_[%w_]+%.lua$") or p:match("/sh_[%w_]+%.lua$") then walk(p, "the start file") end end
	local list = io.popen and io.popen('dir /b /s "' .. LUA:gsub("/", "\\") .. 'entities" "' .. LUA:gsub("/", "\\") .. 'weapons" 2>nul')
	local files = 0
	for line in list:lines() do
		local p = line:gsub("\r", ""):gsub("\\", "/"):match("/lua/(%a+/[%w_/]+%.lua)$")
		if p then files = files + 1; walk(p, "GMod", true) end -- (GMod itself sends a scripted entity's one file)
	end
	list:close()
	check.eq(files > 5, true, files); check.eq(n > 100, true, n)
	check.eq(table.concat(lack, ", "), "")
end)
