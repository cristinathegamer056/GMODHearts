-- core/gcstep.lua and sh_gcstep.lua (TEST ONLY switch): steps only in a fight, nothing at all when off, no setting of the collector touched
local check = require("lib.check")
local Gc = require("kh2sora.core.gcstep")

check.run("n steps a frame in a fight, none without; a time limit; an error ends it for good", function()
	local t, asked = 0, {}
	local function step(...) asked[#asked + 1] = table.concat({ ... }, " ") t = t + 0.00001 return #asked % 50 == 0 end
	local G = Gc.new()
	check.eq(Gc.tick(G, 0, true, function() return t end, step), false); check.eq(#asked, 0)
	Gc.tick(G, 100, false, function() return t end, step); check.eq(#asked, 0)
	Gc.tick(G, 20, true, function() return t end, step); check.eq(#asked, 20)
	for _, a in ipairs(asked) do check.eq(a, "step 0") end
	Gc.tick(G, 9999, true, function() return t end, step); check.eq(#asked <= 20 + 112, true, "1 ms: " .. #asked)
	check.eq(Gc.line(G):find("^frames=2 steps=62 ms=0.62 a frame, rounds=2 longest=0.1 ms") ~= nil, true); check.eq(Gc.line(G), nil)
	local n = 0
	check.eq(Gc.tick(G, 5, true, function() return t end, function() n = n + 1 error("no") end), true)
	check.eq(Gc.tick(G, 5, true, function() return t end, step), false); check.eq(n, 1); check.eq(G.bad:find("no") ~= nil, true)
end)

for _, server in ipairs({ false, true }) do
	check.run("the glue, " .. (server and "server" or "client"), function()
		local old, hooks, cbs, logs, made, t = {}, {}, {}, {}, {}, 0
		local function put(k, v) old[#old + 1] = { k, rawget(_G, k) } _G[k] = v end
		local fight, steps = false, {}
		put("SERVER", server); put("CLIENT", not server); put("include", function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end)
		put("KH2Sora", { Log = function(...) logs[#logs + 1] = string.format(...) end, BossList = function() return { fight and {} or nil } end, BossFightOn = function() return fight end })
		put("hook", { Add = function(e, _, f) hooks[e] = f end, Remove = function(e) hooks[e] = nil end })
		put("cvars", { AddChangeCallback = function(n, f) cbs[n] = f end })
		local function cv(n) made[#made + 1] = n return { GetInt = function() return 0 end } end
		put("CreateConVar", cv); put("CreateClientConVar", cv); put("SysTime", function() return t end)
		put("collectgarbage", function(w, a) steps[#steps + 1] = w .. a return false end)
		assert(loadfile("addon/kh2sora/lua/kh2sora/sh_gcstep.lua"))()
		local name, ev = server and "kh2sora_test_gcstep_sv" or "kh2sora_test_gcstep", server and "Tick" or "Think"
		check.eq(made[1], name); check.eq(next(hooks), nil, "off: no hook")
		cbs[name](name, "0", "128")
		hooks[ev](); check.eq(#steps, 0, "no fight")
		fight = true; hooks[ev](); hooks[ev](); check.eq(#steps, 256)
		fight = false; hooks[ev](); t = 6; hooks[ev](); check.eq(#steps, 256); check.eq(#logs, 1); check.eq(logs[1]:find("GCSTEP " .. (server and "sv" or "cl") .. " frames=2 steps=128", 1, true) ~= nil, true)
		cbs[name](name, "128", "0"); check.eq(next(hooks), nil); check.eq(#logs, 1)
		_G.collectgarbage = function() error("broken") end
		cbs[name](name, "0", "4"); fight = true; hooks[ev](); check.eq(next(hooks), nil, "off after an error"); check.eq(logs[2]:find("off after an error") ~= nil, true)
		for _, s in ipairs(steps) do check.eq(s, "step0") end
		for i = #old, 1, -1 do _G[old[i][1]] = old[i][2] end
	end)
end
