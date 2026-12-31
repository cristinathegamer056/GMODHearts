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
function VM:Sub(b) self.x, self.y, self.z = self.x - b.x, self.y - b.y, self.z - b.z end
function VM:Add(b) self.x, self.y, self.z = self.x + b.x, self.y + b.y, self.z + b.z end
function VM:Mul(k) self.x, self.y, self.z = self.x * k, self.y * k, self.z * k end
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
	local get = { Model = function(s) return s.mdl or "models/kh2sora/sora_body.mdl" end, Pos = function(s) return s.pos end, Mode = function(s) return s.mode end,
		ModeGFR = function(s) return s.gfr end, ClockFrac = function() return 0 end, DrawPos = function(s) return s.pos end, Yaw = function(s) return s.yaw end,
		KS_mseq = function() return 1 end, KS_hfront = function() return false end, KS_hlow = function() return false end,
		Sequence = function() return 1 end, Cycle = function() return 0 end }
	for k, f in pairs(get) do p["Get" .. k] = f end
	function p:SetPos(v) self.pos = v end
	function p:SetupBones() end
	p.rb = { Vector(-20, -20, 0), Vector(20, 20, 73) }
	function p:GetRenderBounds() return self.rb[1], self.rb[2] end
	function p:SetRenderBounds(a, b) self.rb = { a, b } end
	function p:GetModelRenderBounds() return Vector(-30, -30, 0), Vector(30, 30, 90) end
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

check.run("D-BOSS-550: he floats with the claymore: his body is turned as the hold's own clock has him, like his place and what he carries; in every other hold as before (his own screen, another player's)", function()
	for _, own in ipairs({ true, false }) do
		for _, full in ipairs({ true, false }) do
			hold, waits = nil, nil
			local p = player(0)
			me = own and p or player(0)
			KH2Sora.BossHandsFull = function() return full end
			KH2Sora.BossDrawnTime = function() return now end
			p.yaw = 90 -- (the server is ahead)
			hold = { slot = 252, seq = "saix_claymore_cap252", len = 120, t0 = now, at = Vector(10, 0, 5), yaw = 45 }
			check.eq(frame(p).draw_yaw, full and 45 or nil)
			hold.yaw = 60; check.eq(frame(p).draw_yaw, full and 60 or nil)
		end
	end
	hold, KH2Sora.BossHandsFull = nil, nil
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

-- Data Axel plan Task 9: his pose has the motion's root taken out (gen captures[slot].root: x left, y up, z ahead, yaw to the left; DATA mset 254)
check.run("a capture motion with a root: he is drawn where it takes him, turned with it, on his own screen and a friend's; without one at its place", function()
	local u = require("kh2sora.core.units").khcm_to_u
	local root = { x = { [0] = 0, 100, 200 }, y = { [0] = 0, 50, 300 }, z = { [0] = 0, 10, 40 }, yaw = { [0] = 0, -math.pi / 2, -math.pi } }
	for _, own in ipairs({ true, false }) do
		hold, waits = nil, nil
		local p = player(0)
		me = own and p or player(0)
		p.yaw = 90
		frame(p)
		KH2Sora.BossDrawnTime = function() return now end
		local function at(g)
			hold = { slot = 254, seq = "axel_cap254", len = 2, t0 = now + 1 / 144 - g / 60, at = Vector(5, 6, 7), root = root }
			local a = frame(p)
			return a.draw_org, a.draw_yaw, KH2Sora.DrawOrigin(p)
		end
		local o, y = at(0)
		check.near(o.x, 5, 1e-6); check.near(o.y, 6, 1e-6); check.near(o.z, 7, 1e-6); check.near(y, 90, 1e-6)
		local eng
		o, y, eng = at(1.5) -- facing +y: his left is -x
		check.near(o.x, 5 - u(150), 1e-4); check.near(o.y, 6 + u(25), 1e-4); check.near(o.z, 7 + u(175), 1e-4); check.near(y, 90 - 135, 1e-4)
		check.near(eng.z, 7 + u(175), 1e-4, "the KH2 camera's feet too")
		-- the motion takes his bones metres away from him: the engine must not cull him by his standing size (live: gone from the picture 4.7 m off)
		check.eq(p.rb[2].x > u(700), true); check.eq(p.rb[1].x < -u(700), true)
		o = at(9)
		check.near(o.z, 7 + u(300), 1e-4, "held on its last frame")
		hold.at = nil
		check.near(frame(p).draw_org.z, u(300), 1e-4, "his place is not here yet: from where the engine has him")
		hold = nil
		check.eq((frame(p).draw_org or p.pos).z, 0)
		check.eq(p.rb[1].x, -20, "his own size again"); check.eq(p.rb[2].z, 73)
		hold = { slot = 252, seq = "axel_cap252", len = 2, t0 = now, at = Vector(5, 6, 7) }; frame(p); check.eq(p.rb[2].x > 100, true)
		cv.kh2sora_feature_anim = 0; frame(p); check.eq(p.rb[2].z, 73, "switched off in the middle of it"); cv.kh2sora_feature_anim = 1
	end
end)

-- review of Task 9b: sv_boss.lua's release turns him (NetworkVar Yaw) at once, the clients draw the hold 1 to 3 pictures longer: Overtaker run out jumped 6.7 m
check.run("the hold's own facing turns the root, whatever way he looks by then", function()
	local u = require("kh2sora.core.units").khcm_to_u
	local root = { x = { [0] = 0, 350 }, y = { [0] = 0, 200 }, z = { [0] = 0, 100 }, yaw = { [0] = 0, -math.rad(135) } }
	for _, own in ipairs({ true, false }) do
		waits = nil
		local p = player(0)
		me = own and p or player(0)
		KH2Sora.BossDrawnTime = function() return now end
		hold = { slot = 254, seq = "axel_cap254", len = 1, t0 = now - 1, at = Vector(5, 6, 7), root = root, yaw = 90 }
		p.yaw = 90
		local a = frame(p).draw_org
		for _, y in ipairs({ -45, 180, 10 }) do
			p.yaw = y
			local b = frame(p)
			check.near(b.draw_org.x, 5 - u(350), 1e-4, "yaw " .. y); check.near(b.draw_org.y, 6 + u(100), 1e-4); check.near(b.draw_yaw, -45, 1e-4)
			check.near(b.draw_org.x, a.x, 1e-9)
		end
		hold = nil
	end
end)

check.run("D-BOSS-604: in a boss's arrival and farewell he plays the motion the scene gives him, with its soft change; a model without it or a Drive form: not", function()
	hold, waits = nil, nil
	local p, has = player(Pack.mode_id("idle")), true
	me = p
	local real = p.LookupSequence
	function p:LookupSequence(n) if n:find("^gs_scene") then return has and 7 or -1 end return real(self, n) end
	KH2Sora.BossEndingPose = function() return { base = "gs_scene_guard", frame = 40, len = 160, blend = 10 } end
	KH2Sora.GestureVariant = function(s, b) return s .. "_b" .. b end
	local a = frame(p); check.eq(a.base, "gs_scene_guard"); check.eq(a.seq, "gs_scene_guard_b10"); check.eq(a.cycle, 0.25); check.eq(a.gesture, nil, "he holds the Keyblade")
	has = false; check.eq(frame(p).base, "idle"); has = true
	KH2Sora.BossEndingPose, KH2Sora.GestureVariant = nil, nil
	check.eq(frame(p).base, "idle")
	-- after it he begins anew: what he did as the boss was called (here: his guard) has no end to play any more
	cv.kh2sora_feature_battlestance, cv.kh2sora_feature_recovery = 1, 1
	local function after(scene)
		local q = player(Pack.mode_id("guard")); me = q
		for _ = 1, 20 do frame(q) end
		q.mode = Pack.mode_id("idle")
		if scene then KH2Sora.BossEndingPose = function() return { base = "gs_scene_guard", frame = 40, len = 160, blend = 10 } end; frame(q); KH2Sora.BossEndingPose = nil end
		return frame(q).base
	end
	check.eq(after(false), "a010_27"); check.eq(after(true), "idle")
end)

check.run("D-BOSS-473: in KH2's start scene Sora stands in his battle idle from its frame 0 on, with the scene's own time: his face to the camera at 202 to 240; and on from there after it", function()
	local Intro = require("kh2sora.core.bossintro")
	hold, waits = nil, nil
	KH2Sora.BossDrawnTime = function() return now end
	cv.kh2sora_feature_battlestance, cv.kh2sora_feature_recovery = 1, 1
	for _, own in ipairs({ true, false }) do
		local near, seq = false, 1
		KH2Sora.StanceMode = function() return near and 1 or 0 end
		local p = player(Pack.mode_id("idle"))
		p.GetKS_bmode, p.GetKS_mseq = function() return near and 1 or 0 end, function() return seq end
		function p:GetNW2Float(k, d) return self.nw2[k] or d end
		function p:GetNW2String(k, d) return self.nw2[k] or d end
		me = own and p or player(0)
		local from = now
		local function go(to, f) while now < to do p.gfr = math.floor((now - from) * 60) + 77; f(frame(p)) end end
		go(now + 0.5, function(a) check.eq(a.base, "idle", "before it: the field's") end)
		local t0 = now + 1 / 144
		p.nw2.kh2sora_introt, p.nw2.kh2sora_intro = t0, Intro.text(t0, 5, { 1, 2, 3 }, 90)
		go(t0 + 5.7, function(a)
			local g = (now - t0) * 60
			if g > 40 then near = true end -- (the stance's own timer)
			if g >= 0 then check.eq(a.base, "bidle", "GFR " .. g); check.near(a.frame, g % 300, 0.01, "GFR " .. g) end
		end)
		near = false; go(now + 0.05, function() end) -- (drawn a tick behind)
		go(now + 0.1, function(a) check.eq(a.base ~= "bidle", true, "the enemy is gone: as ever") end)
		-- he has moved in between: his own clock again
		near, seq = true, 2; go(now + 1, function() end)
		local a = frame(p); check.eq(math.abs(a.frame - (now - t0) * 60 % 300) > 3, true, "his own clock")
		-- our own short shot (no place for him): nothing changes; empty hands: nothing either
		near, seq, t0 = false, 3, now
		p.nw2.kh2sora_introt, p.nw2.kh2sora_intro = t0, Intro.text(t0, 5)
		go(now + 2, function(b) check.eq(b.base ~= "bidle", true) end)
		p.nw2.kh2sora_intro = Intro.text(t0, 5, { 1, 2, 3 }, 90)
		KH2Sora.EmptyHands = function() return true end; go(now + 0.2, function(b) check.eq(b.base, "idle", "empty hands") end); KH2Sora.EmptyHands = nil
		p.mode = Pack.mode_id("run"); go(now + 0.2, function(b) check.eq(b.base ~= "bidle", true, "he runs") end)
	end
	KH2Sora.StanceMode = function() return 0 end
	cv.kh2sora_feature_battlestance, cv.kh2sora_feature_recovery = nil, nil
end)

check.run("another model while the hold has him wide (a Drive ends): that one's own size after it", function()
	waits = nil
	local p = player(0)
	me = p
	KH2Sora.BossDrawnTime = function() return now end
	hold = { slot = 252, seq = "axel_cap252", len = 2, t0 = now, at = Vector(5, 6, 7) }
	frame(p); check.eq(p.rb[2].x > 100, true)
	p.mdl = "models/kh2sora/SORA_BODY.mdl"; p.rb = { Vector(-30, -30, 0), Vector(30, 30, 90) } -- (the engine gives a new model its own)
	frame(p); check.eq(p.rb[2].x > 100, true, "wide again")
	hold = nil
	frame(p); check.eq(p.rb[2].z, 90); check.eq(p.rb[1].x, -30)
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

-- Garry's Mod's movement has him (sh_engmove.lua): no idle pose in the water
check.run("deep water and ladders: KH2's motions he has, by time in the water and by his height on a ladder; no sounds or effects of theirs; himself again on land", function()
	for _, own in ipairs({ true, false }) do
		for _, form in ipairs({ 0, 5 }) do
			hold, waits, KH2Sora.DownT0 = nil, nil, nil
			local p, way, v = player(Pack.mode_id("run")), nil, 150
			cv.kh2sora_feature_drive = 1
			p.GetKS_form = function() return form end
			me = own and p or player(0)
			p.OnGround = function() return false end
			p.GetVelocity = function() return { x = v, y = 0, z = 0 } end
			KH2Sora.EngineWay, KH2Sora.EngineDeep = function(q) return q == p and way or nil end, function() return true end
			for _ = 1, 10 do frame(p) end
			check.eq(frame(p).engine, nil)
			p.mode, way = 0, "water"
			local a = frame(p); check.eq(a.base, "glide"); check.eq(a.engine, true); check.eq(a.mode, "none"); check.eq(a.form, form ~= 0 and form or nil)
			local f = a.frame; check.eq(frame(p).frame > f, true, "it runs")
			KH2Sora.EngineDeep = function() return false end
			check.eq(frame(p).base, "fall"); p.OnGround = function() return true end; check.eq(frame(p).base, "run", "he wades")
			KH2Sora.EngineDeep, p.OnGround = function() return true end, function() return false end; frame(p)
			v = 0; a = frame(p); check.eq(a.base, "fall"); check.eq(a.frame >= 12, true, "its loop, not its start: " .. a.frame)
			way, p.pos = "ladder", Vector(0, 0, 100)
			a = frame(p); check.eq(a.base, "climb"); f = a.frame; check.eq(f >= 20 and f <= 30, true)
			for _ = 1, 30 do check.eq(frame(p).frame, f, "still") end
			p.pos = Vector(0, 0, 105); check.eq(frame(p).frame ~= f, true, "with his way")
			way, p.mode = nil, Pack.mode_id("run"); a = frame(p); check.eq(a.engine, nil); if not own then check.eq(a.base, "run") end
		end
	end
	KH2Sora.EngineWay, cv.kh2sora_feature_drive = nil, nil
end)

check.run("the skateboard: he leans with the ground and is drawn lower by what the hill's edge lifts his middle; the board's file not there: as ever", function()
	hold, waits = nil, nil
	local p = player(Pack.mode_id("run"))
	me = p
	for _ = 1, 5 do frame(p) end
	local z = frame(p).draw_org.z
	KH2Sora.BoardFloor = function(who, pick, at) check.eq(who, p); check.eq(pick.mode, "run"); check.near(at.z, 0, 1e-6) return 7 end
	KH2Sora.BoardAngle = function(_, yaw) return Angle(-20, yaw, 5) end
	check.near(frame(p).draw_org.z, z - 7, 1e-6)
	local ang; p.SetPlaybackRate, p.SetCycle, p.SetRenderAngles = function() end, function() end, function(_, a) ang = a end
	hooks["UpdateAnimation/kh2sora_anim"](p); check.eq(ang.p, -20); check.eq(ang.r, 5)
	KH2Sora.BoardFloor, KH2Sora.BoardAngle = nil, function() return nil end
	frame(p); hooks["UpdateAnimation/kh2sora_anim"](p); check.eq(ang.p, 0); KH2Sora.BoardAngle = nil; hooks["UpdateAnimation/kh2sora_anim"](p); check.eq(ang.r, 0)
end)
