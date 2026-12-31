-- The white over a player's own screen (cl_white.lua, core/whitefade.lua; D-BOSS-73): the end scene of a boss, Sora beaten.
local check = require("lib.check")
local WhiteFade = require("kh2sora.core.whitefade")

check.run("at: up from `from` to `full`, white to `hold`, back by `done`; without hold / done it stays white", function()
	local w = { from = 420, full = 547, hold = 577, done = 614 }
	for g, a in pairs({ [0] = 0, [420] = 0, [483.5] = 0.5, [547] = 1, [560] = 1, [577] = 1, [595.5] = 0.5, [614] = 0, [900] = 0 }) do
		check.near(WhiteFade.at(w, g), a, 1e-9, "GFR " .. g)
	end
	check.eq(WhiteFade.at({ from = 10, full = 20 }, 5000), 1)
	check.eq(WhiteFade.at({ from = 10, full = 10, hold = 12, done = 12 }, 11), 1, "no way up, no way down")
end)

check.run("cut: from the white it had, back in len GFR, then nil", function()
	check.near(WhiteFade.cut(0.6, 0, 37), 0.6, 1e-9); check.near(WhiteFade.cut(0.6, 18.5, 37), 0.3, 1e-9)
	check.eq(WhiteFade.cut(0.6, 37, 37), nil); check.eq(WhiteFade.cut(0, 0, 37), nil)
end)

local hooks, rects, logs = {}, {}, {}
_G.CLIENT = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.surface = { SetDrawColor = function(r, g, b, a) rects[#rects + 1] = { r, g, b, a, added = KH2Sora.Added() } end, DrawTexturedRect = function() end, SetMaterial = function() end }
_G.CreateMaterial = function() return {} end
local open = 0
_G.cam = { Start2D = function() open = open + 1 end, End2D = function() open = open - 1 end }
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
local added = false -- light that is added (D-BOSS-476)
_G.BLEND_SRC_ALPHA, _G.BLEND_ONE, _G.BLENDFUNC_ADD = 4, 1, 0
_G.render = { OverrideBlend = function(on) added = on end }
KH2Sora.Added = function() return added end
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_white.lua"))()

check.run("the glue: the strongest of all that ask, once, over the whole HUD (PostDrawHUD); one that fails is dropped with one line", function()
	local draw = hooks["PostDrawHUD/kh2sora_white"]
	draw(); check.eq(#rects, 0, "nobody asks")
	local a, b = 0.25, nil
	KH2Sora.WhiteAdd("a", function() return a end); KH2Sora.WhiteAdd("b", function() return b end)
	draw(); check.eq(#rects, 1); check.eq(rects[1][1] .. ":" .. rects[1][4], "255:64") check.eq(rects[1].added, true) check.eq(added, false, "put back")
	b = 1; draw(); check.eq(#rects, 2); check.eq(rects[2][4], 255)
	a, b = 0, nil; draw(); check.eq(#rects, 2)
	b = 0.5; KH2Sora.WhiteAdd("b", function() return b, true end); draw(); check.eq(rects[3][1] .. ":" .. rects[3][3] .. ":" .. rects[3][4], "0:0:128", "black"); rects[3] = nil
	-- the town's dark under the end scene's white (hidden arena): the white over it, whoever asked first
	for _, ids in ipairs({ { "w", "d" }, { "d", "w" }, { "a1", "z1" }, { "z1", "a1" } }) do
		for _, v in ipairs({ { 1, 1 }, { 1, 0.5 }, { 0.25, 1 } }) do
			KH2Sora.WhiteAdd(ids[1], function() return v[1] end); KH2Sora.WhiteAdd(ids[2], function() return v[2], true end)
			b = nil; local n = #rects; draw(); check.eq(#rects, n + 2)
			check.eq(rects[n + 1][1] .. ":" .. rects[n + 1][4], "0:" .. math.floor(v[2] * 255 + 0.5), "the dark first"); check.eq(rects[n + 2][1] .. ":" .. rects[n + 2][4], "255:" .. math.floor(v[1] * 255 + 0.5), "the white over it")
			rects[n + 1], rects[n + 2] = nil, nil
			KH2Sora.WhiteAdd(ids[1], nil); KH2Sora.WhiteAdd(ids[2], nil)
		end
	end
	draw(); check.eq(#rects, 2, "gone again")
	KH2Sora.WhiteAdd("b", function() error("oops") end)
	a = 1; draw(); draw(); check.eq(#rects, 4, "the other one still shows")
	check.eq(open, 0, "every Start2D ended")
	check.eq(#logs, 1); check.eq(logs[1]:find("WHITE b: ", 1, true), 1)
end)

check.run("both files reach the client", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local s = f:read("*a"); f:close()
	for _, n in ipairs({ "core/whitefade", "cl_white" }) do check.eq(s:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n) end
	local w, b = s:find('include("kh2sora/cl_white.lua")', 1, true), s:find('include("kh2sora/cl_boss.lua")', 1, true)
	check.eq(w ~= nil and w < b, true, "loaded before those who use it")
end)
