-- cl_hud.lua and the HUD pieces beside it under small GMod stubs (no game). Glue tests:
--   local S = require("lib.hud_stub").new({ cv = { ConVar = value }, groups = { {ag, opts}, ... }, files = { "cl_x.lua" } })
-- The bake = tests/fixtures/hud_fake.lua with `groups` added (S.add_ag; MADE-UP rows), or a real local build's gen/hud.lua
-- with KH2SORA_HUD_GEN=<file> (then `groups` is left out: S.real = true). made = true: the made-up bake always, for a test about rows of its own.
--   S.K = KH2Sora, S.me = the local player (S.me.nw = his NW2 vars), S.cv, S.logs, S.hooks, S.nets[name] = receiver
--   S.think(); S.paint() -> number of polygons; S.polys = { { mat, blend, r, g, b, a, {x, y, u, v} ... } } of that paint
--   S.box(n0) -> x0, y0, x1, y1 of the polygons from n0 on; S.seen(text); S.cost() = KB a frame, warm
--   S.shot(name): SHOT=<dir> writes that paint's polygons to <dir>/<name>.txt, the format of tools/hud_shot.py (HUD H4)
local M = {}

local C = 0x80808080

-- adds an animation group of one sprite group with one part (made-up art: sprite 1 of the fixture) to t.seqs.gauge
-- o = { rect = {l, t, r, b}, f0, f1, tx, tx1, ty, flags, c0, c1, noloop, loop0, loop1, text_x, col4 = {tl, tr, bl, br} }
function M.add_ag(t, ag, o)
	local q = t.seqs.gauge
	local r = o.rect or { 0, 0, 10, 10 }
	local function push(a, row)
		local n = a[0] == nil and 0 or #a + 1
		a[n] = row
		return n
	end
	local c = o.col4 or { C, C, C, C }
	local s = push(q.sprites, { 4, 0, 12, 8, 0, 0, c[1], c[2], c[3], c[4] })
	local p = push(q.parts, { r[1], r[2], r[3], r[4], s })
	local g = push(q.sgroups, { p, 1 })
	local a = push(q.anims, { o.flags or 0x7031, g, o.f0 or 0, o.f1 or 9, o.tx or 0, o.tx1 or o.tx or 0, o.ty or 0, o.ty or 0, 0, 0, 0, 0,
		0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, o.c0 or C, o.c1 or o.c0 or C })
	q.agroups[ag] = { a, 1, o.noloop or 0, 0, o.loop0 or 0, o.loop1 or 0, 0, 0, 0, 0, o.text_x or 0 }
end

function M.new(o)
	o = o or {}
	local S = { hooks = {}, logs = {}, polys = {}, nets = {}, now = 100, dt = 1 / 60, real = os.getenv("KH2SORA_HUD_GEN") ~= nil and not o.made, sounds = {} }
	local T
	if S.real then
		T = dofile(os.getenv("KH2SORA_HUD_GEN"))
	else
		T = dofile("tests/fixtures/hud_fake.lua")
		for _, g in ipairs(o.groups or {}) do M.add_ag(T, g[1], g[2]) end
	end
	if o.edit then o.edit(T) end
	S.bake = T
	S.cv = { kh2sora_feature_hud = 1, kh2sora_debug_hud = 1, kh2sora_hp_scale = 5, kh2sora_drive_max = 9 }
	for k, v in pairs(o.cv or {}) do S.cv[k] = v end
	_G.CLIENT, _G.SERVER = true, false
	_G.NULL = { nul = true }
	_G.GetConVar = function(n)
		return { GetBool = function() return (tonumber(S.cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(S.cv[n]) or 0 end,
			GetInt = function() return math.floor(tonumber(S.cv[n]) or 0) end, GetString = function() return tostring(S.cv[n] or "") end }
	end
	_G.CreateClientConVar = function(n, d)
		if S.cv[n] == nil then S.cv[n] = tonumber(d) or d end
		return _G.GetConVar(n)
	end
	_G.hook = { Add = function(ev, name, fn) S.hooks[ev .. "/" .. name] = fn end }
	_G.net = { Receive = function(n, fn) S.nets[n] = fn end, ReadUInt = function() return table.remove(S.msg, 1) end, ReadBool = function() return table.remove(S.msg, 1) == true end,
		ReadInt = function() return table.remove(S.msg, 1) end }
	_G.IsValid = function(e) return e ~= nil and e ~= false and not e.nul and not e.gone end
	_G.CurTime, _G.RealTime = function() return S.now end, function() return S.now end
	_G.FrameTime = function() return S.dt end
	local w, h = o.w or 1920, o.h or 1080
	_G.ScrW, _G.ScrH = function() return w end, function() return h end
	_G.Material = function(n)
		return { n = n, IsError = function() return false end, GetTexture = function() return { IsError = function() return false end } end }
	end
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	local mat, r, g, b, a, blend = "", 0, 0, 0, 0, 0
	local rec, n, rects = true, 0, 0
	_G.BLENDFUNC_ADD, _G.BLENDFUNC_REVERSE_SUBTRACT = 1, 2
	S.blend = function() return blend end
	_G.render = { OverrideBlend = function(on, _, _, f) blend = on and f or 0; S.switches = (S.switches or 0) + 1 end }
	_G.surface = { SetMaterial = function(m) mat = m.n end, SetDrawColor = function(x, y, z, k) r, g, b, a = x, y, z, k end,
		DrawPoly = function(v)
			n = n + 1
			if not rec then return end
			local p = { mat = mat, blend = blend, r = r, g = g, b = b, a = a }
			for i = 1, #v do p[i] = { v[i].x, v[i].y, v[i].u, v[i].v } end
			S.polys[#S.polys + 1] = p
			S.draws = S.draws + 1
		end,
		DrawRect = function() rects = rects + 1 end, DrawOutlinedRect = function() end }
	-- meshes land in S.polys like surface's polygons; o.nomesh = a GMod without them: every polygon by itself
	S.draws = 0
	require("lib.mesh_stub")(S, { none = o.nomesh, blend = function() return blend end, rec = function() return rec end, empty = function() return not rec end,
		drawn = function(k) n = n + k end })
	_G.Color = function(x, y, z, k) return { x, y, z, k } end
	local me = { nw = {}, form = 0, alive = true, hp = 100, max = 100, pts = 300, left = 0, total = 0, lock = _G.NULL }
	S.me = me
	function me:Alive() return self.alive end
	function me:Health() return self.hp end
	function me:GetMaxHealth() return self.max end
	function me:GetKS_form() return self.form end
	function me:GetDrivePts() return self.pts end
	function me:GetFormLeft() return self.left end
	function me:GetFormTotal() return self.total end
	function me:GetLockTarget() return self.lock end
	function me:GetNW2Int(k, d) local v = self.nw[k]; if v == nil then return d end return v end
	me.GetNW2Float = me.GetNW2Int
	_G.LocalPlayer = function() return me end
	S.sora = true
	local K = {
		Log = function(f, ...) S.logs[#S.logs + 1] = string.format(f, ...) end,
		IsSora = function() return S.sora end,
		Sound = { play_ui = function(s) S.sounds[#S.sounds + 1] = s end, loop_ui = function() end, stop_ui = function() end },
		GenLoad = { read = function() return T end },
	}
	_G.KH2Sora = K
	S.K = K
	for _, f in ipairs(o.files or {}) do
		if f ~= "cl_hud.lua" and not K.HudDraw then dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua") end
		dofile("addon/kh2sora/lua/kh2sora/" .. f)
	end
	if not K.HudDraw then dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua") end
	function S.think()
		S.hooks["Think/kh2sora_hud_load"]()
		S.hooks["Think/kh2sora_hud_costume"]()
		S.hooks["Think/kh2sora_hud"]()
	end
	-- the HUDPaint hooks in o.paint order (default: cl_hud's alone)
	function S.paint()
		S.polys, n, rects = rec and {} or S.polys, 0, 0
		for _, k in ipairs(o.paint or { "kh2sora_hud" }) do
			local fn = S.hooks["HUDPaint/" .. k]
			if fn then fn() end
		end
		S.rects = rects
		return n
	end
	function S.run(frames) for _ = 1, frames do S.paint() end end
	function S.box(test)
		local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in ipairs(S.polys) do
			if not test or test(p) then
				for i = 1, #p do
					x0, y0, x1, y1 = math.min(x0, p[i][1]), math.min(y0, p[i][2]), math.max(x1, p[i][1]), math.max(y1, p[i][2])
				end
			end
		end
		return x0, y0, x1, y1
	end
	function S.seen(text)
		local c = 0
		for _, l in ipairs(S.logs) do if l:find(text, 1, true) then c = c + 1 end end
		return c
	end
	function S.cost()
		rec = false
		S.run(300)
		local low = require("lib.garbage")(S.paint)
		rec = true
		K.HudDraw.mesh.drop() -- those meshes hold nothing
		return low
	end
	function S.shot(name)
		local dir = os.getenv("SHOT")
		if not dir then return end
		local f = assert(io.open(dir .. "/" .. name .. ".txt", "w"))
		for _, p in ipairs(S.polys) do
			f:write(p.mat, " ", p.blend, " ", p.r, " ", p.g, " ", p.b, " ", p.a)
			for i = 1, #p do f:write(" ", p[i][1], " ", p[i][2], " ", p[i][3], " ", p[i][4]) end
			f:write("\n")
		end
		f:close()
	end
	return S
end

return M
