-- cl_gesture.lua under small GMod stubs: the rows for the menus, a pick, the two console commands, the reasons, a build without them.
-- With the real rules (core/gesture.lua); the whole way to the server: tests/test_gesture_whole.lua
local check = require("lib.check")
local GM = require("kh2sora.core.gesturemenu")

local now, cv, cmds, logs, lines, asked = 100, { kh2sora_feature_gestures = "1" }, {}, {}, {}, {}
local why, sora, reads, menu, taken = nil, true, 0, true, {}
local gen
_G.CLIENT = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.GetConVar = function(n) return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetString = function() return cv[n] or "" end } end
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.RealTime = function() return now end
_G.IsValid = function(e) return e ~= nil end
_G.LocalPlayer = function() return "me" end
local K
local function load(t)
	gen, reads, logs, lines, asked, taken = t, 0, {}, {}, {}, {}
	why, sora, menu, cv.kh2sora_feature_gestures = nil, true, true, "1"
	_G.KH2Sora = {
		Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
		OwnLine = function(t2) lines[#lines + 1] = t2 end,
		IsSora = function() return sora end,
		GenLoad = { read = function(_, rel, o) reads = reads + 1; check.eq(rel, "kh2sora/gen/gestures.lua"); check.eq(o.mine, true, "his own build"); return gen end },
		GestureState = function(p) check.eq(p, "me"); return { on = true, build = true, sora = true, alive = true, [why or "nothing"] = true } end,
		GestureAsk = function(id) asked[#asked + 1] = id end,
		CMenuGestures = function(src) taken[#taken + 1] = src; return menu end,
	}
	K = _G.KH2Sora
	dofile("addon/kh2sora/lua/kh2sora/cl_gesture.lua")
end
local P = { parts = { { seq = "gs_x", len = 10, loop = false } }, blend_in = 8, blend_out = 8 }
local ALL = {}
for _, e in ipairs(require("kh2sora.core.gesture").LIST) do ALL[e.id] = P end
local function labels() local o = {} for i, r in ipairs(K.GestureRows(true)) do o[i] = r.label end return table.concat(o, ", ") end
local function logged(s) local n = 0 for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end return n end

check.run("switched off: no rows, the build is not read, the commands say why and send nothing", function()
	load(ALL); cv.kh2sora_feature_gestures = "0"
	check.eq(K.GestureRows(true), nil); check.eq(reads, 0)
	cmds.kh2sora_gestures(); cmds.kh2sora_gesture(nil, nil, { "wave" })
	check.eq(#asked, 0); check.eq(#taken, 0); check.eq(table.concat(lines, "|"), GM.WHY.off .. "|" .. GM.WHY.off)
end)

check.run("a pick goes to the server and is on top the next time; read once", function()
	load(ALL)
	check.eq(labels(), "Greetings, Feelings, Sit and rest")
	check.eq(K.GestureChoose("think", "pad"), true); check.eq(asked[1], "think"); check.eq(logged("GESTURE pick think ok=1 why=- src=pad"), 1)
	check.eq(labels(), "Think, Greetings, Feelings, Sit and rest"); check.eq(K.GestureLast(), "think"); check.eq(reads, 1); check.eq(#lines, 0)
end)

check.run("he cannot: nothing is sent, the reason as one line, the last one stays", function()
	load(ALL); why = "water"
	local ok, w = K.GestureChoose("wave", "cmd")
	check.eq(ok, false); check.eq(w, "water"); check.eq(#asked, 0); check.eq(lines[1], GM.WHY.water); check.eq(K.GestureLast(), nil)
	check.eq(K.GestureRows(true)[1].state, 1); check.eq(K.GestureWhy(), "water")
	why = nil; sora = false; check.eq(K.GestureWhy(), "sora"); check.eq(K.GestureRows(true)[1].rows[1].why, "sora")
end)

check.run("the reason is read again after a tenth of a second, at a press at once", function()
	load(ALL); K.GestureRows(true); why = "air"
	check.eq(K.GestureRows()[1].state, 0); check.eq(K.GestureRows(true)[1].state, 1)
	why = nil; now = now + 0.11; check.eq(K.GestureRows()[1].state, 0)
end)

check.run("a build that lacks some: they are no rows, one log line; the console's name says so", function()
	load({ wave = P, sit = P, relax = { parts = {} } }) -- (a broken row is none: the rules would refuse it)
	check.eq(labels(), "Greetings, Sit and rest"); check.eq(#K.GestureRows(true)[2].rows, 1)
	check.eq(logged("GESTURES not in this build: hi, cheer, victory, relax, arms, think, shrug, look, breath, crouch"), 1); check.eq(logged("GESTURES"), 1)
	cmds.kh2sora_gesture(nil, nil, { "cheer" }); check.eq(#asked, 0); check.eq(lines[1], GM.WHY.nobuild)
end)

check.run("a build without them at all: no row, one log line, no error", function()
	load(nil)
	check.eq(#K.GestureRows(true), 0); K.GestureRows(true); check.eq(reads, 1); check.eq(logged("GESTURES not in this build"), 1)
	check.eq(K.GestureChoose("wave", "cmd"), false); check.eq(lines[1], GM.WHY.nobuild); check.eq(K.GestureList(), nil)
end)

check.run("only the host's build lacks them: every row grey, a line says so, nothing is sent", function()
	load(ALL); K.GestureHostLacks = function() return true end
	check.eq(K.GestureWhy(), "hostbuild"); check.eq(K.GestureRows(true)[1].state, 1); check.eq(K.GestureRows(true)[1].rows[1].why, "hostbuild")
	cmds.kh2sora_gesture(nil, nil, { "wave" }); check.eq(#asked, 0); check.eq(lines[1], GM.WHY.hostbuild)
	K.GestureHostLacks = function() return false end; check.eq(K.GestureWhy(), nil)
end)

check.run("kh2sora_gesture <name>: any case; a wrong name lists the names", function()
	load(ALL)
	cmds.kh2sora_gesture(nil, nil, { "WAVE" }); check.eq(asked[1], "wave")
	cmds.kh2sora_gesture(nil, nil, {}); cmds.kh2sora_gesture(nil, nil, { "dance" })
	check.eq(#asked, 1); check.eq(logged("ERROR usage: kh2sora_gesture wave|hi|cheer|victory|relax|arms|think|shrug|look|breath|crouch|sit"), 2)
end)

check.run("kh2sora_gestures: the command menu's page; without that menu one line says where they are", function()
	load(ALL)
	cmds.kh2sora_gestures(); check.eq(taken[1], "cmd"); check.eq(#lines, 0)
	menu = false; cmds.kh2sora_gestures(); check.eq(#lines, 1); check.eq(lines[1]:find("page Sora", 1, true) ~= nil, true)
	K.CMenuGestures = nil; cmds.kh2sora_gestures(); check.eq(#lines, 2)
end)

check.run("for the settings: the built ones in order, with their group", function()
	load({ hi = P, sit = P })
	local l = K.GestureList()
	check.eq(#l, 2); check.eq(l[1].id .. l[2].id, "hisit"); check.eq(l[2].group, "Sit and rest")
end)
