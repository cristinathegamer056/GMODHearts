-- core/fxready.lua: which of Sora's effects are decoded ahead of a boss fight; cl_fxready.lua: when, and its one line
local check = require("lib.check")
local Ready = require("kh2sora.core.fxready")

check.run("it begins with this player's own fight and lasts until no boss is left", function()
	local R = Ready.new()
	check.eq(Ready.step(R, 1, false, false), false)
	check.eq(Ready.step(R, 2, false, true), false, "somebody else's fight")
	check.eq(Ready.step(R, 3, true, true), true); check.eq(R.since, 3)
	R.said = true
	check.eq(Ready.step(R, 4, false, true), true, "he is beaten, the others go on"); check.eq(R.since, 3); check.eq(R.said, true)
	check.eq(Ready.step(R, 5, false, false), false)
	check.eq(Ready.step(R, 6, true, true), true); check.eq(R.since, 6); check.eq(R.said, nil, "a new fight: its own line")
end)

check.run("the spells in their order; 32 bits: Reflect and Cure only", function()
	local function known(s) return s ~= "magnet" end
	local slots = { "fire", nil, "reflect", "magnet" }
	check.eq(table.concat(Ready.spells(known, slots, false), " "), "reflect cure fire")
	check.eq(table.concat(Ready.spells(known, slots, true), " "), "reflect cure")
	check.eq(table.concat(Ready.spells(function(s) return s == "cure" end, slots, false), " "), "cure", "Reflect not learned")
	check.eq(Ready.lean("x64"), false); check.eq(Ready.lean("x86"), true); check.eq(Ready.lean(nil), true)
end)

check.run("held before a fight: from ten seconds of it on, and at once in one", function()
	local R = Ready.new()
	check.eq(Ready.step(R, 100, false, false, true), false); check.eq(Ready.step(R, 109, false, false, true), false); check.eq(Ready.step(R, 110, false, false, true), true)
	check.eq(R.fight, false)
	check.eq(Ready.step(R, 111, true, true, true), true); check.eq(R.fight, true); check.eq(R.since, 111)
	check.eq(Ready.step(R, 112, false, false, true), true); check.eq(R.fight, false)
	check.eq(Ready.step(R, 113, false, false, false), false, "no Sora any more")
	check.eq(Ready.step(R, 114, true, true, false), true)
end)

check.run("time that is left", function()
	local S
	local function go(n, cap, floor, ft) for i = 1, n do Ready.frame(S, ft(i), cap, floor) end return S.ms end
	local function flat(f) return function() return 1 / f end end
	local function rough(a, b) return function(i) return i % 2 == 0 and 1 / a or 1 / b end end
	S = Ready.spare(); check.near(go(200, 144, 0.1, rough(140, 148)), 1, 1e-9, "at the cap")
	check.near(go(60, 144, 0.1, rough(100, 125)), 0.1, 1e-9, "not any more")
	check.eq(go(300, 144, 0, rough(100, 125)), 0, "no floor: nothing"); check.near(go(200, 144, 0, rough(140, 148)), 1, 1e-9, "and back")
	S = Ready.spare(); check.near(go(200, 60, 0.1, rough(58, 62)), 1, 1e-9, "fps_max 60")
	S = Ready.spare(); check.near(go(200, 300, 0.1, flat(60)), 1, 1e-9, "the screen's own rate: as even as that")
	S = Ready.spare(); check.near(go(200, 0, 0.1, rough(130, 180)), 1, 1e-9, "no cap, fast")
	S = Ready.spare(); check.near(go(400, 0, 0.1, rough(80, 110)), 0.1, 1e-9, "no cap, slow")
	S = Ready.spare(); go(200, 144, 0.1, flat(144)); Ready.frame(S, 0.5, 144, 0.1); check.near(S.ms, 1, 1e-9, "a hitch says nothing")
	S = Ready.spare(); check.eq(Ready.frame(S, 0, 0, 0.1), 1, "not known")
end)

check.run("under a cap nobody sees it, as long as it stays under it", function()
	-- a game that needs `base` s a frame and is held at 144
	local function game(base, more)
		local S, ms, sum, frames, time = Ready.spare(), 0, 0, 0, 0
		for i = 1, 6000 do
			local ft = math.max(1 / 144, base * (i % 2 == 0 and 1.03 or 0.97) + ms / 1000)
			ms = Ready.frame(S, ft, 144, 0.3, more)
			if i > 1000 then sum, frames, time = sum + ms, frames + 1, time + ft end
		end
		return sum / frames, frames / time
	end
	local ms, fps = game(0.003, true); check.eq(ms > 2.8, true, ms); check.eq(fps > 143, true, fps)
	ms, fps = game(0.0055, true); check.eq(ms > 0.8 and ms < 1.7, true, "1.4 ms are left: " .. ms); check.eq(fps > 139, true, fps)
	ms, fps = game(0.003, false); check.near(ms, 1, 1e-6, "in a fight")
	ms, fps = game(0.009, true); check.near(ms, 0.3, 1e-6, "none left")
	-- a slow PC with steady frames, without a cap and with one it does not reach; one that is held just at its cap
	local function steady(base, cap, frames)
		local S, ms, time, n = Ready.spare(), 0, 0, 0
		for i = 1, frames do
			local ft = math.max(cap > 0 and 1 / cap or 0, base + ms / 1000)
			ms = Ready.frame(S, ft, cap, 0.3, true)
			if i > frames / 2 then time, n = time + ft, n + 1 end
		end
		return n / time
	end
	for _, cap in ipairs({ 0, 144, 300 }) do local f = steady(1 / 40, cap, 6000); check.eq(f > 38.4, true, "40 fps, fps_max " .. cap .. ": " .. f) end
	local f = steady(1 / 70, 60, 6000); check.eq(f > 59.2, true, "70 fps held at 60: " .. f)
	f = steady(1 / 61, 60, 6000); check.eq(f > 58.2, true, "61 held at 60: " .. f)
	local S = Ready.spare(); for i = 1, 300 do Ready.frame(S, i % 2 == 0 and 1 / 180 or 1 / 230, 0, 0.3, true) end
	check.near(S.ms, 1, 1e-6, "no cap: it would be seen, so no more than in a fight")
end)

check.run("given back when no boss is called", function()
	local K = {}
	check.eq(Ready.given(K, 100, false, false), false); check.eq(Ready.given(K, 800, false, false), false, "still at work")
	check.eq(Ready.given(K, 900, false, true), false); check.eq(Ready.given(K, 1499, false, true), false); check.eq(Ready.given(K, 1500, false, true), true)
	check.eq(Ready.given(K, 1600, false, false), true, "it stays given back")
	check.eq(Ready.given(K, 1700, true, false), false); check.eq(Ready.given(K, 5000, true, false), false, "a long fight")
	check.eq(Ready.given(K, 5001, false, false), false); check.eq(Ready.given(K, 5600, false, false), false); check.eq(Ready.given(K, 5601, false, false), true, "ten minutes after it, ready or not")
	K = {}; Ready.given(K, 0, false, false); check.eq(Ready.given(K, 1799, false, false), false); check.eq(Ready.given(K, 1800, false, false), true, "never ready")
end)

check.run("whom he fought last, for 14 days", function()
	local t = Ready.fight_text("roxas", 1000000)
	check.eq(Ready.fought(t, 1000000 + 86400 * 13), "roxas"); check.eq(Ready.fought(t, 1000000 + 86400 * 15), nil)
	check.eq(Ready.fought(t, 100), nil, "a clock set back far"); check.eq(Ready.fought(nil, 5), nil); check.eq(Ready.fought("rubbish", 5), nil)
end)

check.run("cl_fxready: before a fight, for one who has fought", function()
	local names = { "CLIENT", "include", "CreateClientConVar", "GetConVar", "hook", "IsValid", "LocalPlayer", "UnPredictedCurTime", "NULL", "KH2Sora", "CurTime", "SysTime", "cookie", "jit", "GetGlobal2String" }
	local blist = ""
	local old = {}
	for i, n in ipairs(names) do old[i] = rawget(_G, n) or false end
	local now, think, kept, mine, list, logs, warm = 10, nil, nil, nil, {}, {}, 0
	local function con(n) return { GetBool = function() return n == "kh2sora_feature_bosses" or n == "kh2sora_feature_fx" or n == "kh2sora_feature_master" end } end
	_G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and blist or d end
	_G.CLIENT, _G.NULL, _G.GetConVar, _G.CreateClientConVar, _G.jit = true, false, con, con, { arch = "x64" }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.hook = { Add = function(_, _, fn) think = fn end }
	_G.IsValid = function(e) return e ~= nil and e ~= false end
	local me = { GetNW2Entity = function(_, _, no) return mine or no end, GetNW2Float = function() return 0 end }
	_G.LocalPlayer = function() return me end
	_G.UnPredictedCurTime, _G.CurTime, _G.SysTime = function() return now end, function() return now end, function() return 0 end
	_G.cookie = { GetString = function() return kept end, Set = function(_, v) kept = v end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, BossList = function() return list end, IsSora = function() return true end,
		FX = { decoded = function() return { busy = false, n = 1, mb = 1 } end, form_blade = function() end }, FormNeeds = function(_, id) return id == 4 and { "m1", "m2" } or nil end,
		FormWarm = function() warm = warm + 1 end, FormKeys = function() end }
	local ok, err = pcall(function()
		local function wait(s) for _ = 1, s * 10 do now = now + 0.1 think() end end
		dofile("addon/kh2sora/lua/kh2sora/cl_fxready.lua")
		local F = KH2Sora.FxReady
		wait(15); check.eq(F.held(), false, "no boss in the server's build: nothing for a fight that cannot come")
		blist = "roxas=Roxas"
		wait(15); check.eq(F.held(), true); check.eq(F.all(), false, "never fought: no more than his gauge pays"); check.eq(F.boss(), nil); check.eq(warm, 0)
		mine = { GetBossName = function() return "roxas" end }; list = { mine }; wait(1)
		check.eq(F.fight(), true); check.eq(F.boss(), nil, "he is here"); check.eq(kept:match("^roxas %d+$") ~= nil, true)
		mine, list = nil, {}; wait(1); check.eq(F.fight(), false); check.eq(F.all(), true); check.eq(F.boss(), "roxas")
		-- the next map
		dofile("addon/kh2sora/lua/kh2sora/cl_fxready.lua"); F = KH2Sora.FxReady; warm, logs = 0, {}
		wait(5); check.eq(F.all(), false, "the first ten seconds are the map's"); wait(20)
		check.eq(F.all(), true); check.eq(F.boss(), "roxas"); check.eq(warm, 2); check.eq(#logs, 1); check.eq(logs[1]:find("FX ready for a fight to come", 1, true) ~= nil, true)
		wait(580); check.eq(F.all(), true); wait(30); check.eq(F.all(), false, "ten minutes without a boss"); check.eq(F.boss(), nil); check.eq(F.held(), true, "the spells stay")
		check.eq(logs[2]:find("given back", 1, true) ~= nil, true); wait(60); check.eq(#logs, 2, "said once")
		mine = { GetBossName = function() return "roxas" end }; list = { mine }; wait(1); check.eq(F.all(), true)
		mine, list = nil, {}; wait(1); check.eq(F.boss(), "roxas"); wait(610); check.eq(F.boss(), nil)
	end)
	for i, n in ipairs(names) do _G[n] = old[i] or nil end
	if not ok then error(err, 0) end
end)

check.run("his start wait; single pieces, one a call, each once, a broken one is named", function()
	check.eq(Ready.intro(10, 0, 4), false, "no wait"); check.eq(Ready.intro(10, 9, 4), true); check.eq(Ready.intro(13, 9, 4), false)
	local L, done = Ready.list(), {}
	for _, k in ipairs({ "a", "b", "a" }) do Ready.add(L, k, function() done[#done + 1] = k if k == "b" then error("no b") end end) end
	check.eq(Ready.one(L), "a"); check.eq(#done, 1)
	local k, err = Ready.one(L); check.eq(k, "b"); check.eq(err:find("no b") ~= nil, true)
	check.eq(Ready.one(L), nil); Ready.add(L, "a", function() done[9] = 1 end); check.eq(Ready.one(L), nil, "once a map"); check.eq(L.n, 2)
end)

check.run("cl_fxready: held, the forms in the list, one line when all is decoded", function()
	local names = { "CLIENT", "include", "CreateClientConVar", "GetConVar", "hook", "IsValid", "LocalPlayer", "UnPredictedCurTime", "NULL", "KH2Sora", "CurTime", "SysTime" }
	local old = {}
	for i, n in ipairs(names) do old[i] = rawget(_G, n) or false end
	local cv, now, logs, think = { kh2sora_feature_bosses = 1, kh2sora_feature_fx = 1, kh2sora_feature_master = 1, kh2sora_feature_anti = 1 }, 10, {}, nil
	local function con(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end } end
	local introt, warm, scene = 0, {}, ""
	local boss, mine, spells, forms = nil, nil, { busy = true, n = 0, mb = 0 }, { busy = true, n = 0, mb = 0 }
	_G.CLIENT, _G.NULL, _G.GetConVar, _G.CreateClientConVar = true, false, con, con
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.hook = { Add = function(_, _, fn) think = fn end }
	_G.IsValid = function(e) return e ~= nil and e ~= false end
	_G.LocalPlayer = function() return { GetNW2Entity = function(_, _, no) return mine or no end, GetNW2Float = function() return introt end, GetNW2String = function(_, k) check.eq(k, "kh2sora_intro"); return scene end } end
	_G.UnPredictedCurTime, _G.CurTime, _G.SysTime = function() return now end, function() return now end, function() return 0 end
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, BossList = function() return { boss } end,
		MagicDecoded = function() return spells end, FX = { decoded = function() return forms end, form_blade = function(k) warm[#warm + 1] = k .. " blade" end },
		FormNeeds = function(_, id) return id == 4 and { "m1", "m2" } or nil end, FormWarm = function(p) warm[#warm + 1] = p end,
		FormKeys = function(k) warm[#warm + 1] = k .. " scale" end, Sound = { form_ready = function(id) warm[#warm + 1] = id .. " sounds" end } }
	dofile("addon/kh2sora/lua/kh2sora/cl_fxready.lua")
	local F = KH2Sora.FxReady
	local function step(s) now = now + s; think() end
	local ok, err = pcall(function()
		step(1); check.eq(F.held(), false)
		boss = {}; step(1); check.eq(F.held(), false, "not his fight")
		mine = boss; step(1); check.eq(F.held(), true); check.eq(F.waits(), true)
		check.eq(#warm, 0); step(0.01); check.eq(#warm, 1, "one piece a frame"); check.eq(warm[1], "m1")
		for _ = 1, 9 do step(0.01) end
		check.eq(table.concat(warm, ","), "m1,m2,master scale,master blade,4 sounds")
		check.eq(F.intro(), false); introt = now - 1; check.eq(F.intro(), true); introt = now - 4.5; check.eq(F.intro(), false)
		scene = require("kh2sora.core.bossintro").text(introt, 5); check.eq(F.intro(), true, "KH2's scene: 300 GFR"); introt = now - 5.5; scene = require("kh2sora.core.bossintro").text(introt, 5); check.eq(F.intro(), false)
		spells = { busy = false, n = 9, mb = 12 }; step(3); check.eq(F.waits(), false); check.eq(#logs, 0, "the forms still wait")
		spells.rough = true; forms = { busy = false, n = 50, mb = 40 }; step(1); check.eq(#logs, 0, "the spells are not smoothed yet"); spells.rough = false; step(1); step(1)
		check.eq(#logs, 1); check.eq(logs[1]:find("spells n=9 MB=12.0, forms n=50 MB=40.0, pieces 5", 1, true) ~= nil, true, logs[1])
		spells = nil; check.eq(F.waits(), false, "the magic is off")
		check.eq(#warm, 5, "nothing twice"); cv.kh2sora_test_fxlate = 1; step(1); check.eq(F.held(), false); cv.kh2sora_test_fxlate = 0
		boss, mine = nil, nil; step(1); check.eq(F.held(), false)
		local Forms = require("kh2sora.core.forms")
		for _, id in ipairs(F.forms()) do check.eq(Forms.DEFS[id].noMenu, nil, "no Anti Form: it is in no list") end
		local n = #F.forms(); KH2Sora.AntiPick = function() return true end
		check.eq(#F.forms(), n + 1); check.eq(F.forms()[n + 1], 6, "he has it in his list"); KH2Sora.AntiPick = function() return false end; check.eq(#F.forms(), n)
	end)
	for i, n in ipairs(names) do _G[n] = old[i] or nil end
	if not ok then error(err, 0) end
end)

check.run("both files are sent and loaded", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	for _, n in ipairs({ "core/fxready", "cl_fxready" }) do check.eq(init:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n) end
	check.eq(init:find('include("kh2sora/cl_fxready.lua")', 1, true) > init:find('include("kh2sora/cl_fx.lua")', 1, true), true)
end)
