-- cl_live.lua for the ability screen (HUD H4): raw presses are only kept while kh2sora_feature_hud is 1 (nobody reads them
-- otherwise, and an old one must not work the page later). Small GMod stubs (no game).
local check = require("lib.check")
local inbox, recv, tick, hud = {}, nil, 10, false
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook, _G.IsValid, _G.LocalPlayer = { Add = function() end }, function() return false end, function() return nil end
_G.engine = { TickCount = function() return tick end }
local function read() return table.remove(inbox, 1) end
_G.net = { Receive = function(_, fn) recv = fn end, ReadUInt = read, ReadBool = read, ReadFloat = read, ReadString = read }
_G.KH2Sora = { Log = function() end, PadGate = require("kh2sora.core.padgate").new(), AbilOn = function() return hud end }
dofile("addon/kh2sora/lua/kh2sora/cl_live.lua")
local function press(b) inbox = { 1, true, false, 0, 0, b, b }; recv() end

check.run("test_cl_live_raw", function()
	press(8); hud = true; local _, p = KH2Sora.LiveRaw(); check.eq(p, 0, "from before the feature: gone"); check.eq(KH2Sora.TakeLivePress(), 8, "the game still gets it")
	press(8); press(2); _, p = KH2Sora.LiveRaw(); check.eq(p, 10, "kept"); _, p = KH2Sora.LiveRaw(); check.eq(p, 0, "once")
end)
