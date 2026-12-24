-- GMod stand-ins for the ability screen's glue (tests/test_cl_abilmenu.lua). require("lib.abil_stub")(bake file) loads
-- cl_pad / cl_hud / cl_cmenu / cl_abilmenu and returns the test's handles.
return function(bake, mesh)
	local S = { cvars = { kh2sora_feature_hud = 1, kh2sora_debug_hud = 1, kh2sora_test_hudbright = 1, kh2sora_feature_drive = 0, kh2sora_layout = "jp", kh2sora_ap_max = 60,
		kh2sora_feature_roll = 1, kh2sora_roll_level = 3, kh2sora_feature_aircombo = 1, kh2sora_feature_airfinish = 1,
		kh2sora_feature_aerialrecovery = 1 }, sent = {}, files = {}, cmds = {}, logs = {}, ran = {}, keys = {}, sounds = {},
		pad = { buttons = 0, lx = 0, ly = 0 } }
	local now, hooks, polys, mx, my, shot = 100, {}, 0, 0, 0, nil
	local function cv(n)
		return { GetBool = function() return (tonumber(S.cvars[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(S.cvars[n]) or 0 end,
			GetInt = function() return tonumber(S.cvars[n]) or 0 end, GetString = function() return tostring(S.cvars[n] or "") end }
	end
	S.hooks = hooks
	local function clearList(t) for k in pairs(t) do t[k] = nil end end
	_G.CLIENT, _G.SERVER = true, false
	_G.GetConVar, _G.CreateClientConVar = cv, cv
	_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
	_G.concommand = { Add = function(n, fn) S.cmds[n] = fn end }
	_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
	S.chat = {}
	_G.Color, _G.color_white = function() return "c" end, "w"
	_G.chat = { AddText = function(_, _, _, s) S.chat[#S.chat + 1] = s end }
	_G.CurTime, _G.RealTime, _G.FrameTime = function() return now end, function() return now end, function() return 1 / 60 end
	local frameNo = 1
	_G.FrameNumber = function() frameNo = frameNo + 1; return frameNo end
	S.w, S.h = 1920, 1080
	_G.ScrW, _G.ScrH = function() return S.w end, function() return S.h end
	_G.util = { IsBinaryModuleInstalled = function() return true end }
	_G.kh2pad = { Version = "stub", Connected = function() return true end, Name = function() return "DualSense" end,
		Poll = function() return S.pad.lx, S.pad.ly, 0, 0, 0, 0, S.pad.buttons end }
	local require0 = require
	_G.require = function(n) if n == "kh2pad" then return true end return require0(n) end
	_G.include = function(p) return require0((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.file = { Read = function(p, where)
		if where == "DATA" then return S.files[p] end
		local f = assert(io.open(bake, "rb")); local s = f:read("*a"); f:close(); return s
	end, Exists = function(p, where) return where ~= "DATA" or S.files[p] ~= nil end, Write = function(p, s) S.files[p] = s end, CreateDir = function() end }
	_G.render = { OverrideBlend = function(on, src, dst, fn) S.switches = (S.switches or 0) + 1; S.blendOn, S.blendKind = on, on and fn == 2 and 2 or 1; if shot then shot.blend = on and (fn == 2 and 2 or 1) or 0 end end }
	-- mesh: GMod has meshes (cl_hudmesh.lua; S.draws / S.built / S.alive); else every polygon by itself
	S.polys = {}
	if mesh then
		require("lib.mesh_stub")(S, { blend = function() return S.blendOn and S.blendKind or 0 end, rec = function() return S.rec == true end, drawn = function(k) polys = polys + k end })
	else
		_G.Mesh = nil
	end
	_G.BLENDFUNC_ADD, _G.BLENDFUNC_REVERSE_SUBTRACT, _G.BLEND_SRC_ALPHA, _G.BLEND_ONE = 0, 2, 0, 0
	_G.Material = function(n) return { n = n, IsError = function() return false end, GetTexture = function() return { IsError = function() return false end } end } end
	_G.surface = { SetMaterial = function(m) if shot then shot.mat = m.n end end,
		SetDrawColor = function(r, g, b, a) if shot then shot.col = { r, g, b, a } end end,
		DrawPoly = function(v)
			polys = polys + 1
			if not shot then return end
			local o = { shot.mat, shot.blend, unpack(shot.col) }
			for _, p in ipairs(v) do o[#o + 1] = p.x; o[#o + 1] = p.y; o[#o + 1] = p.u; o[#o + 1] = p.v end
			shot[#shot + 1] = table.concat(o, " ")
		end,
		DrawRect = function() if shot then shot[#shot + 1] = "rect 0 " .. table.concat(shot.col, " ") end end, CreateFont = function() end, SetFont = function() end,
		GetTextSize = function() return 1, 30 end, SetTextColor = function() end, SetTextPos = function() end, DrawText = function() end }
	for i, k in ipairs({ "KEY_UP", "KEY_DOWN", "KEY_W", "KEY_S", "KEY_Q", "KEY_E", "KEY_R", "KEY_ENTER", "KEY_PAD_ENTER", "KEY_SPACE",
		"KEY_BACKSPACE", "MOUSE_LEFT", "MOUSE_RIGHT", "FILL" }) do _G[k] = i end
	_G.input = { LookupBinding = function() return "e" end, IsKeyDown = function(k) return S.keys[k] == true end, LookupKeyBinding = function() return nil end }
	_G.gui = { IsGameUIVisible = function() return S.gameui == true end, MousePos = function() return mx, my end }
	_G.vgui = { CursorVisible = function() return S.cursor or S.panel ~= nil and not S.panel.removed end, Create = function()
		local p = {}
		for _, f in ipairs({ "SetSize", "SetPos", "MakePopup", "SetKeyboardInputEnabled", "SetMouseInputEnabled", "SetCursor" }) do p[f] = function() end end
		function p:SetSize(w, h) self.w, self.h = w, h end
		function p:Remove() self.removed = true end
		S.panel = p
		return p
	end }
	local out
	_G.net = require("lib.netend_stub")({ Start = function() out = {} end, WriteUInt = function(v) out[#out + 1] = tostring(v) end, WriteBool = function(v) out[#out + 1] = tostring(v) end,
		WriteString = function(v) out[#out + 1] = v end, SendToServer = function() S.sent[#S.sent + 1] = table.concat(out, " ") end })
	_G.RunConsoleCommand = function(...) S.ran[#S.ran + 1] = table.concat({ ... }, " ") end
	local setfenv0, pcall0 = setfenv, pcall
	_G.CompileString = function(s) return loadstring(s) end
	local me = { alive = true, mode = "idle", sora = true, nw = "" }
	function me:Alive() return self.alive end
	function me:GetMode() return self.mode end
	function me:GetNW2String(_, d) return self.nw ~= "" and self.nw or d end
	S.me = me
	_G.LocalPlayer = function() return me end
	package.loaded["kh2sora.core.loco_pack"] = { mode_name = function(m) return m end }
	_G.KH2Sora = { Log = function(f, ...) S.logs[#S.logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end,
		HasKeyblade = function() return true end, EngineMoves = function() return false end,
		Sound = { play_ui = function(n) S.sounds[#S.sounds + 1] = n end }, GenLoad = { read = function() return dofile(bake) end } }
	for _, f in ipairs({ "cl_pad", "sh_abil", "cl_hud", "cl_cmenu", "cl_abilmenu" }) do dofile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua") end
	_G.require = require0
	local _ = setfenv0, pcall0
	function S.frame(n)
		for _ = 1, n or 1 do
			now = now + 1 / 60
			for _, h in ipairs({ "kh2sora_hud_load", "kh2sora_cmenu", "kh2sora_abilmenu" }) do hooks["Think/" .. h]() end
		end
	end
	function S.skip(s) now = now + s end -- his game stands still that long
	function S.reload() dofile("addon/kh2sora/lua/kh2sora/cl_abilmenu.lua") end -- a new game
	function S.paint() polys, S.switches = 0, 0; S.panel:Paint(S.panel.w, S.panel.h); return polys, S.switches end
	function S.mouse(x, y) mx, my = x, y end
	function S.sound() return S.sounds[#S.sounds] end
	function S.seen(s) for _, l in ipairs(S.logs) do if l:find(s, 1, true) then return true end end return false end
	function S.clear() for _, t in ipairs({ S.sent, S.logs, S.ran, S.sounds }) do clearList(t) end end
	-- one draw as sorted lines (blend, colour, corners), however it was drawn
	function S.lines()
		local t = {}
		local dp = surface.DrawPoly
		local col
		local sc = surface.SetDrawColor
		surface.SetDrawColor = function(r, g, b, a) col = { r, g, b, a } end
		local function line(blend, c, n, at)
			local s = string.format("%d %d %d %d %d", blend, math.floor(c[1]), math.floor(c[2]), math.floor(c[3]), math.floor(c[4]))
			for i = 1, n do s = s .. string.format(" %.3f %.3f %.5f %.5f", at(i)) end
			t[#t + 1] = s
		end
		surface.DrawPoly = function(v) polys = polys + 1; line(S.blendOn and S.blendKind or 0, col, #v, function(i) local p = v[i]; return p.x, p.y, p.u, p.v end) end
		S.rec, S.polys = true, {}
		S.paint()
		S.rec, surface.DrawPoly, surface.SetDrawColor = false, dp, sc
		for _, p in ipairs(S.polys) do line(p.blend, { p.r, p.g, p.b, p.a }, 4, function(i) return unpack(p[i]) end) end
		table.sort(t)
		return t
	end
	-- SHOT=<file>.txt: the polygons of one draw, a line each (tools/hud_shot.py makes the picture)
	function S.shot(suffix)
		local path = os.getenv("SHOT")
		if not path then return end
		path = path:gsub("%.txt$", suffix .. ".txt")
		shot = { blend = 0, col = { 255, 255, 255, 255 } }
		S.paint()
		local f = assert(io.open(path, "w")); f:write(table.concat(shot, "\n"), "\n"); f:close(); shot = nil
	end
	S.frame()
	return S
end
