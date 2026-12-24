-- core/bosswarm.lua: what a boss's first spawn would read, read before it, one piece a second
local check = require("lib.check")
local Warm = require("kh2sora.core.bosswarm")

check.run("waits, then one piece a call; a piece may add others; one that fails is said and left out", function()
	local W, did, asked = Warm.new(), {}, 0
	local list
	list = { { "a", function() did[#did + 1] = "a" list[#list + 1] = { "c", function() did[#did + 1] = "c" end } end }, { "b", function() error("gone") end } }
	local function steps() asked = asked + 1 return asked > 2 and list or nil end
	for _ = 1, 20 do check.eq(Warm.tick(W, false, steps), nil) end
	check.eq(asked, 0, "bosses off: nothing, not even asked")
	for _ = 1, Warm.WAIT do check.eq(Warm.tick(W, true, steps), nil) end
	check.eq(asked, 0)
	Warm.tick(W, false, steps) -- off again: the wait starts anew
	for _ = 1, Warm.WAIT do Warm.tick(W, true, steps) end
	check.eq(asked, 0)
	check.eq(Warm.tick(W, true, steps), nil); check.eq(Warm.tick(W, true, steps), nil) -- (the server's list is not there yet)
	check.eq((Warm.tick(W, true, steps)), "a")
	local n, err = Warm.tick(W, true, steps); check.eq(n, "b"); check.eq(err:find("gone") ~= nil, true); check.eq(W.done, nil)
	check.eq((Warm.tick(W, true, steps)), "c"); check.eq(W.done, true)
	check.eq(Warm.tick(W, true, steps), nil); check.eq(table.concat(did), "ac"); check.eq(asked, 3)
end)

check.run("nothing to read: done", function()
	local W = Warm.new()
	for _ = 1, Warm.WAIT + 1 do Warm.tick(W, true, function() return {} end) end
	check.eq(W.done, true)
end)

check.run("a boss that comes into the list later is read too; one that goes, or the same list again, starts nothing", function()
	local W, did, names = Warm.new(), {}, "roxas=Roxas"
	local function steps() local o = {} for n in names:gmatch("([%w_]+)=") do o[#o + 1] = { n, function() did[#did + 1] = n end } end return o end
	local function secs(n) for _ = 1, n do Warm.list(W, names); Warm.tick(W, true, steps) end end
	secs(20); check.eq(table.concat(did, " "), "roxas"); check.eq(W.done, true)
	names = "roxas=Roxas;axel=Axel"; secs(20); check.eq(table.concat(did, " "), "roxas roxas axel", "(what is read already costs nothing)"); check.eq(W.done, true)
	names = "roxas=Roxas"; secs(20); names = "roxas=Roxas;axel=Axel"; secs(20); check.eq(#did, 3)
	W, did = Warm.new(), {}
	Warm.list(W, ""); names = "roxas=Roxas"; secs(Warm.WAIT + 1); names = "roxas=Roxas;axel=Axel"; secs(20); check.eq(did[#did], "axel", "while the first is being read")
end)

check.run("the glue goes on looking at the server's list", function()
	local old = { _G.KH2Sora, _G.include, _G.GetConVar, _G.timer, _G.SysTime, _G.SERVER, _G.player, _G.GetGlobal2String }
	local tick, list, asked = nil, "roxas=Roxas", {}
	_G.KH2Sora = { Log = function() end, BossWarmSteps = function() asked[#asked + 1] = list; return { { "x", function() end } } end }
	_G.include = function() return Warm end
	_G.GetConVar = function(n) return { GetBool = function() return n == "kh2sora_feature_bosses" end } end
	_G.timer = { Create = function(_, _, _, fn) tick = fn end, Remove = function() tick = function() end end }
	_G.SysTime, _G.SERVER = function() return 0 end, true
	_G.player = { GetHumans = function() return { 1 } end }
	_G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and list or d end
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_bosswarm.lua"))()
	for _ = 1, 20 do tick() end
	check.eq(#asked, 1)
	list = "roxas=Roxas;axel=Axel"; for _ = 1, 20 do tick() end
	check.eq(#asked, 2); check.eq(asked[2], list)
	_G.KH2Sora, _G.include, _G.GetConVar, _G.timer, _G.SysTime, _G.SERVER, _G.player, _G.GetGlobal2String = old[1], old[2], old[3], old[4], old[5], old[6], old[7], old[8]
end)
