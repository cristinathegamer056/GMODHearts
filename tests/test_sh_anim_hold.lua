-- sh_anim.lua's held fighter (D-BOSS-21, boss clock) under small GMod stubs, client: the server puts him beside the boss at once,
-- cl_boss.lua's KH2Sora.BossHold says when the boss is drawn there. Until then he is drawn as he was, then in the hold's pose at
-- its place, and after it as himself again.
local check = require("lib.check")
local cv, hooks, now, frameNo, me = { kh2sora_feature_anim = 1, kh2sora_feature_drawsmooth = 1, kh2sora_feature_drawclock = 1, kh2sora_feature_draworigin = 1 }, {}, 100, 0, nil
local function convar(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetInt = function() return tonumber(cv[n]) or 0 end, GetString = function() return tostring(cv[n] or "") end }
end
local VM = {}
VM.__index = VM
VM.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
function VM.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function VM.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function VM.__mul(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function VM:DistToSqr(b) local d = self - b return d.x * d.x + d.y * d.y + d.z * d.z end
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.CLIENT, _G.SERVER, _G.FCVAR_REPLICATED = true, false, 1
_G.GetConVar, _G.CreateConVar, _G.CreateClientConVar = convar, convar, convar
_G.CurTime, _G.UnPredictedCurTime, _G.RealTime = function() return now end, function() return now end, function() return now end
_G.FrameNumber = function() return frameNo end
_G.engine = { TickInterval = function() return 0.015 end, TickCount = function() return math.floor(now / 0.015 + 1e-6) end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.LocalPlayer = function() return me end
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local hold, waits
_G.KH2Sora = { Log = function() end, IsSora = function() return true end, DrawYaw = function(p) return p.yaw end, StanceMode = function() return 0 end,
	BossHold = function() return hold, waits end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_anim.lua"))()
local Pack = require("kh2sora.core.loco_pack")

local function player(mode)
	local p = { pos = Vector(400, 0, 0), yaw = 30, mode = mode, gfr = 10, nw2 = {} }
	local get = { Model = function() return "models/kh2sora/sora_body.mdl" end, Pos = function(s) return s.pos end, Mode = function(s) return s.mode end,
		ModeGFR = function(s) return s.gfr end, ClockFrac = function() return 0 end, DrawPos = function(s) return s.pos end, Yaw = function(s) return s.yaw end,
		KS_mseq = function() return 1 end, KS_hfront = function() return false end, KS_hlow = function() return false end,
		Sequence = function() return 1 end, Cycle = function() return 0 end }
	for k, f in pairs(get) do p["Get" .. k] = f end
	function p:SetPos(v) self.pos = v end
	function p:SetupBones() end
	function p:Alive() return true end
	function p:EntIndex() return 1 end
	function p:LookupSequence() return 3 end
	function p:GetNW2Int(k, d) return self.nw2[k] or d end
	return p
end
local function frame(p)
	now, frameNo = now + 1 / 144, frameNo + 1
	return KH2Sora.Anim(p)
end

check.run("D-BOSS-80: Sora is down: KH2's blow from the front on the slow clock, on every screen, a cut in; then himself again", function()
	for _, own in ipairs({ true, false }) do
		hold, waits = nil, nil
		local p = player(Pack.mode_id("run"))
		me = own and p or player(0)
		for _ = 1, 10 do frame(p) end
		p.mode = 0
		local t0 = now
		KH2Sora.DownT0 = function() return t0 end
		local a = frame(p)
		check.eq(a.seq, "blow_f"); check.eq(a.mode, "blow"); check.eq(a.form, nil); check.near(a.frame, 60 / 144, 1e-6)
		now = t0 + 58 / 60 - 1 / 144
		check.near(frame(p).frame, 13, 1e-6, "8 + a tenth of 50")
		now = t0 + 248 / 60 - 1 / 144
		check.near(frame(p).frame, 12, 1e-6, "32 of its 28: the loop goes back to 8")
		KH2Sora.DownT0 = function() return 0 end
		p.mode = Pack.mode_id("run")
		check.eq(frame(p).seq ~= "blow_f", true)
	end
end)

check.run("held: as he was drawn until the boss is drawn there, then the hold at its place, then himself again", function()
	for _, own in ipairs({ true, false }) do -- on his own screen, and on another player's
		hold, waits = nil, nil
		local p = player(Pack.mode_id("run"))
		me = own and p or player(0)
		local a
		for _ = 1, 30 do a = frame(p) end
		local seq, f = a.seq, a.frame
		-- the server has placed and turned him, and his control is off (Mode 0); the boss is not drawn there yet
		p.pos, p.yaw, p.mode, waits = Vector(0, 0, 0), 180, 0, true
		for _ = 1, 3 do
			a = frame(p)
			check.eq(a.seq, seq); check.eq(a.frame, f, "stands still"); check.eq(a.draw_yaw, 30)
			check.eq(a.draw_org.x, 400, "where he was")
			check.eq(KH2Sora.DrawOrigin(p).x, 400, "the camera's feet too")
		end
		KH2Sora.ApplyDrawOrigin(p)
		check.eq(p.pos.x, 400, "his body is drawn there")
		hooks["PostRender/kh2sora_draworigin"] = hooks["PostRender/kh2sora_draworigin"] or error("none")
		_G.player = { GetAll = function() return { p } end }
		hooks["PostRender/kh2sora_draworigin"]()
		check.eq(p.pos.x, 0, "the engine's again")
		waits, hold = nil, { slot = 253, seq = "roxas_cap253", len = 100, t0 = now - 10 / 60, at = Vector(5, 6, 7) }
		KH2Sora.BossDrawnTime = function() return now - 0.015 end
		a = frame(p)
		check.eq(a.seq, "roxas_cap253"); check.near(a.frame, 10 + (1 / 144 - 0.015) * 60, 1e-6, "on the boss's drawn time")
		check.eq(a.draw_org.x, 5, "where the server stood him, whatever the engine still draws"); check.eq(a.draw_yaw, nil, "his facing now")
		hold = nil
		a = frame(p)
		check.eq(a.mode ~= "held", true); check.eq((a.draw_org or p.pos).x, 0)
	end
end)

check.run("held from the first frame he is seen: no picture of before, so the hold's own", function()
	local p = player(0)
	me = player(0)
	hold, waits = nil, true
	check.eq(frame(p) ~= nil, true)
end)

check.run("D-BOSS-71: in the end scene his own pose crawls evenly at 144 fps", function()
	local BossFinish = require("kh2sora.core.bossfinish")
	hold, waits = nil, nil
	local p = player(Pack.mode_id("run"))
	me = p
	local first = math.floor(now / 0.015) + 8
	local t0 = first * 0.015 - 0.002
	local function rate(k) return k >= first and BossFinish.tick(t0, k * 0.015, 0.015) or nil end
	KH2Sora.BossSceneTick = function(_, t) return rate(math.floor(t / 0.015 + 0.5)) end
	local n, last, at = 0, nil, math.floor(now / 0.015)
	p.gfr = 100
	for _ = 1, 144 * 5 do
		while at < math.floor((now + 1 / 144) / 0.015 + 1e-4) do at = at + 1; p.gfr = p.gfr + (rate(at) or 0.9) end
		local t = frame(p).t
		if (now - t0) * 60 > 130 then
			if last then check.near(t - last, 6 / 144, 0.01) end
			last, n = t, n + 1
		end
	end
	check.eq(n > 300, true)
	KH2Sora.BossSceneTick = nil
end)
