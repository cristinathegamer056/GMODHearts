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

-- a collector as measured in the game's own LuaJIT: a round is `work` s of steps, near its end one that cannot be cut (0.19 us for each object since the last one)
local function sim(o)
	local t, left, objects, stops, cost, G = 0, o.work, 0, {}, 0, Gc.new()
	local step = function(w, a)
		check.eq(w .. a, "step0")
		local d = 1.7e-6 * (o.slow or 1)
		if left > 0 and left - d <= 0 then
			local s = objects * 0.19e-6 * (o.slow or 1); objects = 0; stops[#stops + 1] = { t, s }
			t, left = t + s + d, 0 return false
		end
		t, left = t + d, left - d
		if left < -0.3 * o.work then left = o.work return true end
		return false
	end
	local base, at = 1 / o.fps, 0
	while at < 120 do
		local from = t
		objects = objects + o.make
		if not o.off then check.eq(Gc.follow(G, true, function() return t end, step), false) end
		local used = t - from; cost = cost + used
		t = from + math.max(base, o.own + used); at = t
	end
	local late, worst = 0, 0
	for _, s in ipairs(stops) do if s[1] > 30 then late = late + 1; worst = math.max(worst, s[2]) end end
	return worst * 1000, late, cost / t, G
end
check.run("its own pace: the stops stay near 10 ms on 60, 120 and 200 FPS and on servers of 33 and 66 ticks, for at most 8 % of the time", function()
	for _, c in ipairs({ { "60", 60, 190, 0.006 }, { "120", 120, 190, 0.005 }, { "200", 200, 100, 0.005 }, { "sv33", 33, 147, 0.004 }, { "sv66", 66, 147, 0.004 } }) do
		local worst, n, share, G = sim({ fps = c[2], make = c[3], own = c[4], work = 0.12 })
		check.eq(n > 3 and worst > 4 and worst < 16, true, ("%s: longest %.1f ms, %d rounds"):format(c[1], worst, n))
		check.eq(share < 0.095, true, ("%s: %.3f"):format(c[1], share)); check.eq(G.share <= Gc.MOST_SHARE, true)
	end
	local _, _, share = sim({ fps = 60, make = 1, own = 0.006, work = 0.12 }); check.eq(share < 0.02, true, "next to no objects: next to no steps " .. share)
	local worst, _, slow = sim({ fps = 60, make = 400, own = 0.012, work = 0.25, slow = 2.5 }); check.eq(slow < 0.12 and worst > 16, true, "too much for it: it does not take more time than it may")
end)
check.run("its own pace: nothing without a fight, no steps after a long frame, an error ends it", function()
	local t, n, G = 0, 0, Gc.new()
	local function step() n = n + 1 t = t + 1e-5 return false end
	local function clock() return t end
	Gc.follow(G, false, clock, step); check.eq(n, 0); check.eq(Gc.line(G), nil)
	for _ = 1, 50 do t = t + 0.01 Gc.follow(G, true, clock, step) end
	check.eq(n > 100, true); local m = n
	t = t + 0.1; Gc.follow(G, true, clock, step); check.eq(n, m, "a long frame"); t = t + 0.01; Gc.follow(G, true, clock, step); check.eq(n > m, true)
	check.eq(Gc.line(G):find("share=%d+%.%d %%$") ~= nil, true)
	t = t + 0.01; check.eq(Gc.follow(G, true, clock, function() error("no") end), true); check.eq(Gc.follow(G, true, clock, step), false)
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
		cbs[name](name, "128", "-1"); fight = true; local n = #steps; for _ = 1, 20 do t = t + 0.01; hooks[ev]() if #steps > n then break end _G.SysTime = function() t = t + 1e-6 return t end end
		check.eq(#steps > n, true, "-1: its own pace"); fight = false
		cbs[name](name, "-1", "0"); check.eq(next(hooks), nil); check.eq(#logs, 2)
		_G.collectgarbage = function() error("broken") end
		cbs[name](name, "0", "4"); fight = true; hooks[ev](); check.eq(next(hooks), nil, "off after an error"); check.eq(logs[3]:find("off after an error") ~= nil, true)
		for _, s in ipairs(steps) do check.eq(s, "step0") end
		for i = #old, 1, -1 do _G[old[i][1]] = old[i][2] end
	end)
end
