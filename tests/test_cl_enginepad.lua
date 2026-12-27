-- cl_pad.lua without the kh2pad module (Steam Deck, Linux): the pad comes from Garry's Mod itself; its own binds for the pad rest while he is Sora.
-- With the module there: nothing of it. Small GMod stubs, no game.
local check = require("lib.check")

local W -- the stub world
local function world(o)
	W = { cv = { joystick = "1", joy_xcontroller_found = "1" }, ax = {}, down = {}, binds = { [121] = "pause", [155] = "+attack" }, frame = 1, hooks = {}, log = {}, sora = true,
		linux = false, focus = true, ui = false, vehicle = false, said = {}, module = false, reads = 0 }
	for k, v in pairs(o or {}) do W[k] = v end
	local function cv(n)
		return { GetBool = function() return (tonumber(W.cv[n]) or 0) ~= 0 end, GetString = function() return tostring(W.cv[n]) end,
			SetString = function() error("a ConVar is written: " .. n) end }
	end
	_G.GetConVar = function(n) return W.cv[n] ~= nil and cv(n) or nil end
	W.made = {}
	_G.CreateClientConVar = function(n, d, save) W.made[n] = { d, save }; if W.cv[n] == nil then W.cv[n] = d end return cv(n) end -- (a saved value stands)
	_G.FrameNumber = function() return W.frame end
	_G.RunConsoleCommand = function(...) error("a console command: " .. table.concat({ ... }, " ")) end
	_G.hook = { Add = function(ev, id, fn) W.hooks[ev .. "/" .. id] = fn end }
	_G.util = { IsBinaryModuleInstalled = function(n) if W.installed then return W.installed(n) end return W.module end }
	_G.kh2pad = nil
	package.loaded.kh2pad = nil
	package.preload.kh2pad = function()
		_G.kh2pad = { Version = "t", Error = function() return "" end, Connected = function() return true end, Name = function() return "DualSense" end,
			Poll = function() return 0.1, 0.2, 1, -1, 0.3, 0.4, 0x80 end }
		return _G.kh2pad
	end
	_G.input = {
		GetAnalogValue = function(i) W.reads = W.reads + 1; return W.ax[i] or 0 end,
		IsButtonDown = function(c) W.reads = W.reads + 1; return W.down[c] == true end,
		LookupKeyBinding = function(c) return W.binds[c] end,
		GetKeyName = function(c) return "K" .. c end,
	}
	if W.old then _G.input.GetAnalogValue = nil end
	_G.system = { HasFocus = function() return W.focus end, IsLinux = function() return W.linux end }
	_G.gui = { IsGameUIVisible = function() return W.ui end }
	_G.IsValid = function(e) return e ~= nil end
	local ply = { InVehicle = function() return W.vehicle end }
	_G.LocalPlayer = function() return ply end
	_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
	_G.RealTime = function() return W.frame end
	W.files = W.files or {}
	_G.file = { Read = function(p, d) return d == "DATA" and W.files[p] or nil end, Write = function(p, s) W.files[p] = s end, CreateDir = function() end }
	_G.KH2Sora = { OwnLine = function(t) W.said[#W.said + 1] = t end, Log = function(f, ...) W.log[#W.log + 1] = string.format(f, ...) end, IsSora = function() return W.sora end }
	dofile("addon/kh2sora/lua/kh2sora/cl_pad.lua")
	return KH2Sora
end
local function read() W.frame = W.frame + 1; return KH2Sora.Pad.Read() end
local function logged(s) for _, l in ipairs(W.log) do if l:find(s, 1, true) then return l end end end
local function bind(code, name) local f = W.hooks["PlayerBindPress/kh2sora_pad"]; return f and f(LocalPlayer(), name or "+attack", true, code) end

check.run("with the module: its values, Garry's Mod's pad is never asked, no bind is touched", function()
	local K = world({ module = true })
	W.down[114] = true
	local p = read()
	check.eq(p.lx, 0.1); check.eq(p.r2, 0.4); check.eq(p.buttons, 0x80); check.eq(W.reads, 0)
	check.eq(W.hooks["PlayerBindPress/kh2sora_pad"], nil); check.eq(K.PadBind(114), false); check.eq(K.PadKey(114), false)
	check.eq(K.EnginePad(), false); check.eq(K.EnginePadTurns(), false); check.eq(K.PadName(), "DualSense")
end)

-- The copy for a Steam Deck brings the Windows module along. Garry's Mod itself (lua/includes/extensions/util.lua) looks for gmcl_kh2pad_<this system>.dll
check.run("only the Windows module there: Linux never loads it and keeps Garry's Mod's own pad, 64-bit Windows (Proton) loads it, 32-bit does not", function()
	for _, c in ipairs({ { "linux64", false }, { "linux", false }, { "linux32", false }, { "win32", false }, { "win64", true } }) do
		local asked = {}
		world({ linux = c[1]:find("linux") ~= nil, installed = function(name)
			local f = "lua/bin/gmcl_" .. name .. "_" .. c[1] .. ".dll"
			asked[#asked + 1] = f
			return f == "lua/bin/gmcl_kh2pad_win64.dll"
		end })
		check.eq(#asked, 1, c[1]); check.eq(KH2Sora.Pad.Loaded, c[2], c[1]); check.eq(_G.kh2pad ~= nil, c[2], c[1] .. ": required"); check.eq(KH2Sora.EnginePad(), not c[2], c[1])
	end
end)

check.run("without it: the same table from Garry's Mod, one reading a frame, Xbox pictures", function()
	local K = world()
	check.eq(read(), nil, "not touched yet"); check.eq(K.PadName(), nil)
	W.down[114], W.down[155], W.ax[4], W.ax[8] = true, true, 32767, -32767
	local p = read()
	check.eq(p.buttons, 0x1); check.eq(p.r2, 1); check.eq(p.l2, 0); check.eq(p.lx, 1); check.eq(p.rx, -1)
	local n = W.reads
	check.eq(K.Pad.Read(), p, "the same table in one frame"); check.eq(W.reads, n)
	check.eq(require("kh2sora.core.glyph").device("pad", K.PadName()), "xbox")
	check.eq(logged("PAD way=engine") ~= nil, true); check.eq(logged("PAD found") ~= nil, true)
	K.PadGate.on = true; check.eq(read().buttons, 0, "a full screen has it"); check.eq(K.Pad.ReadRaw().buttons, 0x1)
end)

check.run("Linux: the Deck's right stick and clicks", function()
	world({ linux = true }); W.cv.joy_xcontroller_found = nil
	W.ax[7], W.down[122] = 32767, true
	check.eq(read(), nil, "no real button yet"); W.down[114] = true; read(); W.down[114] = nil
	local p = read(); check.eq(p.rx, 1); check.eq(p.ry, 0); check.eq(p.buttons, 0x80)
end)

check.run("a pad we do not know, or a game too old: nothing, and Garry's Mod keeps it", function()
	local K = world(); W.cv.joy_xcontroller_found = "0"
	W.down[114] = true
	check.eq(read(), nil); check.eq(bind(155), nil); check.eq(K.PadKey(114), false); check.eq(K.EnginePad(), false)
	K = world({ old = true }); W.down[114] = true
	check.eq(read(), nil); check.eq(K.EnginePad(), false); check.eq(logged("PAD way=none") ~= nil, true)
end)

check.run("kh2sora_debug_nopad 1: no pad, and Garry's Mod's own binds are back", function()
	local K = world(); W.down[114] = true; check.eq(read().buttons, 1); W.cv.kh2sora_debug_nopad = "1"
	check.eq(read(), nil); check.eq(K.PadName(), nil); check.eq(bind(155), nil); check.eq(K.EnginePadTurns(), false)
	W.cv.kh2sora_debug_nopad = "0"; check.eq(read().buttons, 1)
end)

check.run("Garry's Mod's binds of the pad rest while he is Sora, from the first press on", function()
	local K = world()
	check.eq(bind(155), true, "R2 +attack"); check.eq(bind(114, "+jump"), true); check.eq(bind(123, "+speed"), true); check.eq(K.PadBind(148), true)
	check.eq(bind(121, "pause"), nil, "START: the game's menu"); check.eq(bind(107), nil, "mouse 1"); check.eq(bind(33, "+forward"), nil, "a key"); check.eq(bind(nil), nil)
	W.vehicle = true; check.eq(bind(116, "+use"), nil, "in a vehicle Garry's Mod steers: the pad stays its"); W.vehicle = false
	W.sora = false; check.eq(bind(155), nil, "not Sora: all as he had it"); check.eq(K.PadBind(155), false)
end)

check.run("START is never ours, bound or not: the press that closes the menu opened Sora's settings (live, 2026-12-26)", function()
	world(); W.down[121] = true; W.down[114] = true
	check.eq(read().buttons, 0x1); W.binds[121] = nil; check.eq(read().buttons, 0x1)
end)

check.run("its menu, another window: idle; a press from there is not the game's", function()
	world(); W.down[114] = true; read(); W.ui = true
	check.eq(read().buttons, 0); W.ui = false; check.eq(read().buttons, 0); W.down[114] = nil; read(); W.down[114] = true; check.eq(read().buttons, 1)
	W.focus = false; W.ax[4] = 32767; check.eq(read().lx, 0); W.focus = true; check.eq(read().lx, 1)
end)

check.run("a pad that goes away, and comes back", function()
	local K = world(); W.down[114] = true; check.eq(read().buttons, 1)
	W.cv.joy_xcontroller_found = "0"; check.eq(read(), nil, "gone, whatever hangs in it"); check.eq(K.PadName(), nil); check.eq(logged("PAD lost") ~= nil, true)
	W.cv.joy_xcontroller_found = "1"; W.down[114] = nil; check.eq(read(), nil, "back, not touched"); W.down[115] = true; check.eq(read().buttons, 2)
end)

check.run("does the engine turn the view as well: only with joystick on and the right stick out", function()
	local K = world(); W.down[114] = true; read()
	check.eq(K.EnginePadTurns(), false); W.ax[8] = 20000; read(); check.eq(K.EnginePadTurns(), true)
	W.cv.joystick = "0"; check.eq(K.EnginePadTurns(), false); check.eq(read().rx > 0.5, true, "our reading does not ask for the ConVar")
end)

check.run("kh2sora_debug_pad 1: the line to send us, also before a pad counts", function()
	world(); W.cv.kh2sora_debug_pad = "1"; W.down[155] = true; W.cv.joy_xcontroller_found = "0"
	for _ = 1, 30 do W.frame = W.frame + 1; W.hooks["Think/kh2sora_pad_debug"]() end
	local l = logged("PAD raw") or ""
	for _, s in ipairs({ "way=engine", "os=windows", "joystick=1", "found=0", "use=0", "sora=1", "axes=0,0,0,0,0,0", "155/K155/+attack" }) do check.eq(l:find(s, 1, true) ~= nil, true, s .. " in: " .. l) end
	W.log = {}; W.cv.joy_xcontroller_found = "1"
	for _ = 1, 30 do W.frame = W.frame + 1; W.hooks["Think/kh2sora_pad_debug"]() end
	check.eq(logged("use=1") ~= nil, true); check.eq(logged("PAD lx=") ~= nil, true, "the module's old line too")
end)

check.run("the layout: with the module kh2sora_layout as ever and no new ConVar; without it one of its own, West at first, saved, and the player's choice stands", function()
	local K = world({ module = true })
	check.eq(K.LAYOUT_CVAR, "kh2sora_layout"); check.eq(W.made.kh2sora_layout_gmod, nil)
	K = world(); W.cv.kh2sora_layout = "jp" -- Garry's Mod saves the default too: no sign of a choice
	check.eq(K.LAYOUT_CVAR, "kh2sora_layout_gmod"); check.eq(W.made.kh2sora_layout_gmod[1], "west"); check.eq(W.made.kh2sora_layout_gmod[2], true)
	local s = world({ cv = { joystick = "1", joy_xcontroller_found = "1", kh2sora_layout_gmod = "jp" } }); check.eq(GetConVar(s.LAYOUT_CVAR):GetString(), "jp", "chosen earlier")
end)

check.run("everybody who asks for the layout asks for the one in use", function()
	local p, n = io.popen('dir /s /b "addon\\kh2sora\\lua\\*.lua" 2>nul'), 0
	for l in p:lines() do
		local f = assert(io.open(l, "rb")); local src = f:read("*a"); f:close()
		for line in src:gmatch("[^\r\n]+") do
			local code = line:gsub("%-%-.*", "")
			if code:find('"kh2sora_layout"', 1, true) then
				n = n + 1
				check.eq(code:find("LAYOUT_CVAR", 1, true) ~= nil or code:find("CreateClientConVar", 1, true) ~= nil or code:find("env.layout", 1, true) ~= nil, true, l .. ": " .. line)
			end
		end
	end
	p:close(); check.eq(n >= 6, true, "seen " .. n)
end)

check.run("joystick 0 without the module: one line in our box, only with a pad there that has not been felt", function()
	local function think(n) for _ = 1, n or 5 do W.frame = W.frame + 2; if W.hooks["Think/kh2sora_pad_off"] then W.hooks["Think/kh2sora_pad_off"]() end end end
	world(); W.cv.joystick = "0"; think(); check.eq(#W.said, 0, "Windows: the pad comes in with joystick 0 as well (live, 2026-12-26)"); check.eq(W.hooks["Think/kh2sora_pad_off"], nil)
	world({ linux = true }); think(); check.eq(#W.said, 0, "joystick is on")
	W.cv.joystick = "0"; think(); check.eq(#W.said, 1); check.eq(W.said[1]:find("joystick 1", 1, true) ~= nil, true); think(); check.eq(#W.said, 1, "once")
	for _, o in ipairs({ { "joy_xcontroller_found", "0" }, { "kh2sora_debug_nopad", "1" } }) do world({ linux = true }); W.cv.joystick = "0"; W.cv[o[1]] = o[2]; think(); check.eq(#W.said, 0, o[1]) end
	world({ sora = false, linux = true }); W.cv.joystick = "0"; think(); check.eq(#W.said, 0, "not Sora")
	world({ linux = true }); W.cv.joystick = "0"; W.down[114] = true; read(); think(); check.eq(#W.said, 0, "it works all the same")
	world({ module = true }); check.eq(W.hooks["Think/kh2sora_pad_off"], nil)
end)

check.run("kh2sora_debug_pad 1: a short tap is in the log at once, both ways", function()
	world(); W.cv.kh2sora_debug_pad = "1"
	local function think() W.frame = W.frame + 1; W.hooks["Think/kh2sora_pad_debug"]() end
	think(); W.log = {}
	W.down[114] = true; think(); check.eq(logged("down=114/") ~= nil, true); W.log = {}
	think(); check.eq(logged("PAD raw"), nil, "not again while it stays"); W.down[114] = nil; think(); check.eq(logged("down=none") ~= nil, true)
end)

check.run("kh2sora_debug_pad 1: keys come but never a pad: it says what that means, once, and never where a pad is", function()
	local function think() W.frame = W.frame + 1; W.hooks["Think/kh2sora_pad_debug"]() end
	local function run(o, found, key) world(o); W.cv.kh2sora_debug_pad = "1"; W.cv.joy_xcontroller_found = found; think(); W.down[key] = true; think(); think(); W.down[key] = nil; think()
		local n = 0; for _, l in ipairs(W.log) do if l:find("PAD hint", 1, true) then n = n + 1 end end return n end
	check.eq(run({}, "0", 33), 1); check.eq((logged("PAD hint") or ""):find("Gamepad", 1, true) ~= nil, true); check.eq(run({ linux = true }, "0", 107), 1, "the left mouse button")
	check.eq(run({}, "1", 33), 0, "a pad is there"); check.eq(run({ linux = true }, "0", 114), 0, "a pad button"); check.eq(run({ module = true }, "0", 33), 0)
end)

check.run("L1 + View opens the settings, only as Sora; told once for ever, only with a pad in use", function()
	local function think() W.frame = W.frame + 1; W.hooks["Think/kh2sora_pad_settings"]() end
	local K = world(); local n = 0; K.SetMenuPad = function() n = n + 1 end
	think(); check.eq(#W.said, 0, "no pad touched")
	W.down[118] = true; think(); check.eq(#W.said, 1); check.eq(W.said[1]:find("L1", 1, true) and W.said[1]:find("View", 1, true) and true, true, W.said[1]); check.eq(n, 0)
	W.down[120] = true; think(); think(); check.eq(n, 1); check.eq(K.Pad.Read().buttons, 0); W.down[118], W.down[120] = nil, nil; think(); check.eq(#W.said, 1, "once")
	local files = W.files; K = world({ files = files }); W.down[114] = true; think(); check.eq(#W.said, 0, "nor in the next game")
	for _, o in ipairs({ { sora = false }, { vehicle = true } }) do
		K = world(o); n = 0; K.SetMenuPad = function() n = n + 1 end; W.down[118] = true; think(); W.down[120] = true; think(); check.eq(n, 0); check.eq(#W.said, 0)
		W.sora, W.vehicle = true, false; think(); check.eq(n, 0, "an old press does not wait")
	end
	K = world({ module = true }); check.eq(W.hooks["Think/kh2sora_pad_settings"], nil); check.eq(K.PAD_SETTINGS, nil)
end)

check.run("our other bind hooks leave the pad's buttons alone (R1 is not the mouse wheel)", function()
	for _, f in ipairs({ "cl_cmenu", "cl_drive", "cl_magic" }) do
		local src = assert(io.open("addon/kh2sora/lua/kh2sora/" .. f .. ".lua", "rb")):read("*a")
		local body = src:match('hook%.Add%("PlayerBindPress".-\nend%)')
		check.eq(body:find("PadBind(code)", 1, true) ~= nil, true, f)
	end
	for _, f in ipairs({ "cl_abilmenu", "cl_setmenu", "cl_items" }) do
		local src = assert(io.open("addon/kh2sora/lua/kh2sora/" .. f .. ".lua", "rb")):read("*a")
		check.eq(src:match("OnKeyCodePressed%(k%).-LookupKeyBinding"):find("PadKey(k)", 1, true) ~= nil, true, f .. ": a pad button is no key")
	end
end)
