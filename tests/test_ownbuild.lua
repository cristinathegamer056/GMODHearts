-- sv_ownbuild.lua: the server never sends its KH2-made tables. kh2sora_feature_ownbuild 0 counts only where the dev marker
-- file is (git-ignored, never in a release); everywhere else it is ignored, with one console line per server start.
-- The stubs do what GMod does (measured 2026-12-15): an unsaved ConVar is its default again on every map, a saved one stays.
local check = require("lib.check")
local NAME, MARK = "kh2sora_feature_ownbuild", "kh2sora_dev_sendtables.txt"
local cvs, cbs, realTime, boot, said = {}, {}, os.time, 1000, {}
local function cv(v, name)
	local c = { v = v }
	c.GetString = function(s) return s.v end
	c.GetBool = function(s) return s.v == "1" end
	c.SetString = function(s, x)
		local old = s.v; s.v = x
		if old ~= x and cbs[name] then cbs[name](name, old, x) end
	end
	return c
end
local up_ = 1
local AT, ROOT = "addons/kh2sora/" .. MARK, "MOD" -- our addon's folder only, not any folder on the GAME path
local function map(up, dev, start) -- start: what GMod gives the ConVar when it is made (a value an older version saved)
	cbs, said, up_ = {}, {}, up
	cvs[NAME] = cv(start or "1", NAME)
	_G.FCVAR_ARCHIVE = 128
	_G.CreateConVar = function(n, v) cvs[n] = cvs[n] or cv(v, n); return cvs[n] end
	_G.GetConVar = function(n) return cvs[n] end
	_G.cvars = { AddChangeCallback = function(n, f) cbs[n] = f end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.file = { Exists = function(f, where)
		if dev == "elsewhere" then return not (f == AT and where == ROOT) end
		return dev == true and f == AT and where == ROOT
	end }
	_G.SysTime = function() return up_ end
	os.time = function() return boot + math.floor(up_) end
	local print0 = print
	_G.print = function(s) said[#said + 1] = s end
	_G.KH2Sora = {}
	dofile("addon/kh2sora/lua/kh2sora/sv_ownbuild.lua")
	_G.print = print0
	return cvs[NAME].v
end
local function set(v)
	local print0 = print
	_G.print = function(s) said[#said + 1] = s end
	cvs[NAME]:SetString(v)
	_G.print = print0
end
local function fresh() cvs, boot = {}, boot + 1000 end

check.run("nothing set: 1, silent, with and without the marker", function()
	fresh(); check.eq(map(1), "1"); check.eq(#said, 0)
	fresh(); check.eq(map(1, true), "1"); check.eq(#said, 0)
end)
check.run("no marker: server.cfg's 0 on every map never counts, also after a restart; one line per server start", function()
	fresh()
	for start = 1, 2 do
		local lines = 0
		for m = 1, 3 do
			check.eq(map(m * 100), "1", "map " .. m .. ": what the send list reads")
			lines = lines + #said; said = {}
			set("0") -- server.cfg runs after our Lua on every map
			check.eq(cvs[NAME].v, "1", "put back at once")
			lines = lines + #said
			if m == 1 then check.eq(said[1]:find("ignored", 1, true) ~= nil and said[1]:find("^kh2sora: ") ~= nil, true) end
		end
		check.eq(lines, 1, "start " .. start)
		boot = boot + 5000
	end
end)
check.run("a marker anywhere else (the game folder, another addon) does not count", function()
	fresh(); map(1, "elsewhere"); set("0")
	check.eq(cvs[NAME].v, "1"); check.eq(map(90, "elsewhere"), "1")
end)
check.run("no marker: a 0 an older version saved does not count, nor one that was set where the marker was", function()
	fresh(); check.eq(map(1, false, "0"), "1")
	fresh(); map(1, true); set("0")
	check.eq(map(90), "1", "the marker is gone")
end)
check.run("with the marker a 0 counts from the next map on, until the server stops or it is 1 again", function()
	fresh(); map(1, true); set("0")
	check.eq(map(90.4, true), "0"); check.eq(map(400.9, true), "0", "every later map")
	set("1"); check.eq(map(500, true), "1")
	set("0"); boot = boot + 6000
	check.eq(map(1, true), "1", "a new server process")
	fresh(); check.eq(map(1, true, "0"), "1", "a saved 0 does not count either")
end)
-- kh2sora_init.lua's own lines: from the ConVar to the include, and the block that sends
local function init(from, to)
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local s = f:read("*a"):gsub("\r", ""); f:close()
	local a, b = s:find(from, 1, true), select(2, s:find(to, 1, true))
	return assert(loadstring(s:sub(a, b)))
end
check.run("tables are sent only with the flag of sv_ownbuild.lua, so a broken sv_ownbuild.lua sends nothing", function()
	local function sent(flag, own)
		local n = 0
		_G.KH2Sora = { DevSendTables = flag }
		_G.GetConVar = function() return { GetBool = function() return own end } end
		_G.file = { Exists = function() return true end }
		_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
		_G.AddCSLuaFile = function(p) if p:find("/gen/", 1, true) then n = n + 1 end end
		init("-- GENLOAD_MAIN_BEGIN", "-- GENLOAD_MAIN_END")()
		return n
	end
	check.eq(sent(true, false) > 5, true, "dev tree, ownbuild 0")
	check.eq(sent(nil, false), 0, "ownbuild 0, sv_ownbuild.lua did not get that far"); check.eq(sent(false, false), 0)
	check.eq(sent(true, true), 0, "ownbuild 1")
	fresh(); map(1, true); check.eq(KH2Sora.DevSendTables, true)
	fresh(); map(1); check.eq(KH2Sora.DevSendTables, false)
end)
check.run("a flag left from before a Lua reload does not count when sv_ownbuild.lua breaks", function()
	_G.KH2Sora, _G.SERVER, _G.FCVAR_REPLICATED = { DevSendTables = true }, true, 8192
	_G.CreateConVar = function() end
	_G.include = function(p) assert(p == "kh2sora/sv_ownbuild.lua") end -- GMod's include of a file with an error goes on
	init('CreateConVar("kh2sora_feature_ownbuild"', 'include("kh2sora/sv_ownbuild.lua") end')()
	check.eq(KH2Sora.DevSendTables, nil); _G.SERVER = nil
end)
check.run("the marker can not get into a release: ignored by git, named in the lint's list, made by the test driver only", function()
	local function slurp(p) local f = assert(io.open(p, "rb"), p); local s = f:read("*a"); f:close(); return s end
	check.eq(slurp(".gitignore"):find(MARK, 1, true) ~= nil, true, ".gitignore")
	local ex = io.open("tools/release-exclude.txt", "rb")
	if ex then check.eq(ex:read("*a"):find(MARK, 1, true) ~= nil, true, "release-exclude.txt"); ex:close() end
	local p = io.popen('git grep --untracked -l -F "' .. MARK .. '" -- *.ps1 *.py *.cmd *.psm1 2>nul') -- the repo's files, not wt\\ and games\\
	for l in p:lines() do
		l = l:gsub("\\", "/")
		check.eq(l:find("Genload%-Live%.ps1") ~= nil or l:find("GenloadLive%.Tests%.ps1") ~= nil, true, "named in " .. l)
	end
	p:close()
	local q = io.popen("git ls-files --cached -- *" .. MARK .. " 2>nul")
	check.eq(q:read("*a"), "", "not tracked"); q:close()
end)
os.time = realTime
