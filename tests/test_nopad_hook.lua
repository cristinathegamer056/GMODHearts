-- cl_pad.lua under small GMod stubs (no game): kh2sora_debug_nopad 1 hides the real pad from EVERY reader (the field / lock
-- camera read KH2Sora.Pad.Read() without asking for the ConVar: the user's right stick turned every running copy's camera).
local check = require("lib.check")

local cvars, frame, polls = {}, 1, 0 -- cvars: nil = not created yet (cl_input.lua loads after cl_pad.lua)
local function cv(n) return { GetBool = function() return (cvars[n] or 0) ~= 0 end } end
local connected = true
_G.GetConVar = function(n) return cvars[n] ~= nil and cv(n) or nil end
_G.CreateClientConVar = function(n, d) cvars[n] = tonumber(d); return cv(n) end
_G.FrameNumber = function() return frame end
_G.hook = { Add = function() end }
_G.util = { IsBinaryModuleInstalled = function() return true end }
_G.kh2pad = { Version = "test", Error = function() return "" end, Connected = function() return connected end,
	Name = function() return "Xbox test pad" end,
	Poll = function() polls = polls + 1; return 0.1, 0.2, 1, -1, 0.3, 0.4, 0x80 end }
package.preload.kh2pad = function() return _G.kh2pad end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = { Log = function() end }
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end -- core/padgate.lua
dofile("addon/kh2sora/lua/kh2sora/cl_pad.lua")
local Pad = KH2Sora.Pad

local function read() frame = frame + 1; return Pad.Read() end

check.run("nopad not created yet or 0: the pad as before, one poll per frame", function()
	for _, v in ipairs({ false, 0 }) do
		cvars.kh2sora_debug_nopad = v or nil
		polls = 0
		local p = read()
		check.eq(p.lx, 0.1); check.eq(p.ly, 0.2); check.eq(p.rx, 1); check.eq(p.ry, -1)
		check.eq(p.l2, 0.3); check.eq(p.r2, 0.4); check.eq(p.buttons, 0x80)
		check.eq(Pad.Read(), p, "the same table in one frame")
		check.eq(polls, 1)
		check.eq(KH2Sora.PadName(), "Xbox test pad")
	end
	connected = false
	check.eq(read(), nil, "no pad connected")
	check.eq(KH2Sora.PadName(), nil)
	connected = true
end)

check.run("nopad 1: no pad for any reader, sticks and name included; 0 again: back", function()
	cvars.kh2sora_debug_nopad = 1
	check.eq(read(), nil)
	check.eq(Pad.Read(), nil, "again in the same frame")
	check.eq(KH2Sora.PadName(), nil, "the button glyphs do not follow it either")
	cvars.kh2sora_debug_nopad = 0
	check.eq(read().rx, 1)
end)

check.run("another window in front: an idle pad, still connected; back: the pad again", function()
	local front = false
	_G.system = { HasFocus = function() return front end }
	local p = read()
	for _, k in ipairs({ "lx", "ly", "rx", "ry", "l2", "r2", "buttons" }) do check.eq(p[k], 0, k) end
	check.eq(KH2Sora.PadName(), "Xbox test pad", "the button pictures stay")
	front = true
	check.eq(read().buttons, 0x80)
	_G.system = nil
end)

check.run("only cl_pad.lua talks to the native module", function()
	local p = io.popen('dir /s /b "addon\\kh2sora\\lua\\*.lua" 2>nul')
	for l in p:lines() do
		if not l:find("cl_pad.lua", 1, true) then
			local f = assert(io.open(l, "rb"))
			local n = 0
			for line in f:lines() do
				n = n + 1
				local code = line:gsub("%-%-.*", "")
				check.eq(code:find("kh2pad%.[A-Z]"), nil, l .. ":" .. n)
			end
			f:close()
		end
	end
	p:close()
end)
