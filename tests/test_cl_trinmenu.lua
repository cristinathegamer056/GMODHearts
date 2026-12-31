-- cl_trinmenu.lua under small GMod stubs: the Limit row of the command menu's second page asks for Trinity's rules safely: no file, no glue, switched off = no row.
-- The rows: tests/test_cmenu_second.lua ; the real menu: tests/test_cl_cmenu.lua
local check = require("lib.check")
local TM = require("kh2sora.core.trinmenu")
local cmds, logs, lines, cv, there, S, menu, taken, sora, opp
local rules = { can = function(s) if s.duel then return nil, "duel" end if s.why then return nil, s.why end return true end }
_G.CLIENT = true
_G.IsValid = function(e) return e ~= nil end
_G.LocalPlayer = function() return "me" end
_G.RealTime = function() return 100 end
_G.concommand = { Add = function(n, f) cmds[n] = f end }
_G.GetConVar = function(n) if cv[n] == nil then return nil end return { GetBool = function() return cv[n] == 1 end } end
_G.file = { Exists = function(p, w) check.eq(p, "kh2sora/core/trinity.lua"); check.eq(w, "LUA") return there end }
_G.include = function(p) if p == "kh2sora/core/trinity.lua" then assert(there, "included without the file") return rules end return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local K
local function load(o)
	o = o or {}
	cmds, logs, lines, cv, there, S, menu, taken, sora, opp = {}, {}, {}, { kh2sora_feature_trinity = o.cv or 1 }, o.there ~= false, {}, true, {}, true, nil
	if o.cv == "none" then cv = {} end
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, OwnLine = function(t) lines[#lines + 1] = t end, IsSora = function() return sora end,
		TrinityState = o.glue ~= false and function(p) check.eq(p, "me") return S end or nil, DuelOpp = function() return opp end,
		CMenuLimits = function(src) taken[#taken + 1] = src return menu end }
	K = _G.KH2Sora
	dofile("addon/kh2sora/lua/kh2sora/cl_trinmenu.lua")
end

check.run("without the file, without the glue, without or with the switch off: no row, no error; the command says why", function()
	for _, c in ipairs({ { { there = false }, "nodata" }, { { glue = false }, "nodata" }, { { cv = 0 }, "off" }, { { cv = "none" }, "off" }, { { there = false, glue = false, cv = "none" }, "off" } }) do
		load(c[1]); check.eq(K.TrinityRows(true), nil); check.eq(#logs, 0)
		cmds.kh2sora_limit(); check.eq(lines[1], TM.WHY[c[2]]); check.eq(#taken, 0)
	end
end)

check.run("he can; a word of the rules; too little MP; a build without the motion", function()
	load(); check.eq(K.TrinityRows(true)[1].state, 0)
	S.why = "battle"; check.eq(K.TrinityRows(true)[1].why, "battle"); S.why, S.below = nil, true; check.eq(K.TrinityRows(true)[1].state, 2)
	S.why = "ability"; local r, w = K.TrinityRows(true); check.eq(#r, 0); check.eq(w, "ability")
	S.why = "nodata"; check.eq(K.TrinityRows(true), nil); sora = false; check.eq(K.TrinityRows(true)[1].why, "sora")
end)

check.run("in a duel it is grey, also when the glue forgets to say so", function()
	load(); opp = "bob"; check.eq(K.TrinityRows(true)[1].state, 5); check.eq(K.TrinityRows(true)[1].why, "duel")
	K.DuelOpp = nil; check.eq(K.TrinityRows(true)[1].state, 0)
end)

check.run("read again after a tenth of a second, at a press at once", function()
	load(); K.TrinityRows(true); S.why = "busy"; check.eq(K.TrinityRows()[1].state, 0); check.eq(K.TrinityRows(true)[1].state, 5)
	S.why = nil; _G.RealTime = function() return 100.11 end; check.eq(K.TrinityRows()[1].state, 0); _G.RealTime = function() return 100 end
end)

check.run("choosing it calls TrinityAsk once; a refusal does not, and says why; without TrinityAsk nothing", function()
	load(); local n = 0; K.TrinityAsk = function(...) n = n + 1; check.eq(select("#", ...), 0) end -- (no arguments)
	check.eq(K.TrinityChoose(), true); check.eq(n, 1); check.eq(#lines, 0)
	S.why = "charge"; local ok, w = K.TrinityChoose(); check.eq(ok, false); check.eq(w, "charge"); check.eq(n, 1); check.eq(lines[1], TM.WHY.charge)
	S.why, K.TrinityAsk = nil, nil; logs, lines = {}, {}; ok, w = K.TrinityChoose(); check.eq(ok, false); check.eq(w, "noask"); check.eq(#logs + #lines, 0, "the menu logs it: tests/test_cl_cmenu.lua")
end)

check.run("kh2sora_limit opens the list; without the menu a line says where it is", function()
	load(); cmds.kh2sora_limit(); check.eq(taken[1], "cmd"); check.eq(#lines, 0)
	menu = false; cmds.kh2sora_limit(); check.eq(#lines, 1); K.CMenuLimits = nil; cmds.kh2sora_limit(); check.eq(#lines, 2)
end)

check.run("both files are sent and loaded, after the menu", function()
	local f = io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"); local s = f:read("*a"); f:close()
	for _, l in ipairs({ 'AddCSLuaFile("kh2sora/core/trinmenu.lua")', 'AddCSLuaFile("kh2sora/cl_trinmenu.lua")', 'include("kh2sora/cl_trinmenu.lua")' }) do check.eq(s:find(l, 1, true) ~= nil, true, l) end
end)
