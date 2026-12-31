-- sh_anim.lua and sh_gesture.lua's drawing half under small GMod stubs, client: a gesture's sequence, frame and soft change, on his own and on others' screens; the standing after it;
-- a build or a model without them. Rules: tests/test_gesture.lua ; the Move hook: tests/test_gesture_move.lua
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
local gen, logs = require("lib.gesture_fix").gen(), {}
cv.kh2sora_feature_gestures = 1
_G.IN_ATTACK, _G.IN_ATTACK2, _G.IN_BULLRUSH = 1, 2048, 4194304
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, IsSora = function() return true end, DrawYaw = function(p) return p.yaw end, StanceMode = function() return 0 end,
	GenLoad = { when = function(_, rel, _, f) if rel == "kh2sora/gen/gestures.lua" then f(gen) end end } }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_gesture.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_anim.lua"))()
local Pack = require("kh2sora.core.loco_pack")
local Gesture = require("kh2sora.core.gesture")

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

local function sora() -- standing, with a networked state that a test sets
	local p = player(Pack.mode_id("idle"))
	p.atk, p.mseq, p.lacks = 0, 1, {}
	function p:GetKS_atk() return self.atk end
	function p:GetKS_mseq() return self.mseq end
	function p:LookupSequence(n) return self.lacks[n] and -1 or 3 end
	return p
end
-- time goes on as in the game: a tick each 15 ms, two frames a tick
local function play(p, frames)
	local a
	for _ = 1, frames do
		now, frameNo = now + 0.0075, frameNo + 1
		p.gfr = math.floor((now - p.t0) * 60)
		a = KH2Sora.Anim(p)
	end
	return a
end
local function enter(p, id, out) p.atk, p.mseq, p.t0 = id and Gesture.pack(Gesture.number(id), out) or 0, p.mseq + 1, now p.gfr = 0 end

check.run("in with its soft change, its loop, up again, and KH2's standing with the way back: his own screen and a friend's", function()
	for _, own in ipairs({ true, false }) do
		local p = sora() me = own and p or sora()
		p.t0 = now
		check.eq(play(p, 40).base, "idle")
		enter(p, "crouch")
		local a = play(p, 8)
		check.eq(a.seq, "gs_crouch_in_b8") check.eq(a.base, "gs_crouch_in") check.eq(a.mode, "idle") check.eq(a.blend_gfr, 8) check.near(a.cycle, a.frame / 20, 1e-9)
		a = play(p, 60) check.eq(a.seq, "gs_crouch_loop", "the parts fit: a cut") check.eq(a.frame < 30, true)
		local f, jumps = a.frame, 0
		for _ = 1, 200 do a = play(p, 1) if a.frame < f then jumps = jumps + 1 else check.eq(a.frame - f < 1.5, true, "no jerk") end f = a.frame end
		check.eq(jumps, 3, "90 GFR: round three times")
		enter(p, "crouch", true) a = play(p, 8) check.eq(a.seq, "gs_crouch_out_b8")
		enter(p, nil) a = play(p, 8) check.eq(a.base, "idle") check.eq(a.seq, "idle_b8") check.eq(a.blend_gfr, 8)
		enter(p, "sit") check.eq(play(p, 8).seq, "gs_sit_b16")
		enter(p, nil) a = play(p, 8) check.eq(a.seq, "idle_b16") check.eq(a.blend_gfr, 16) a = play(p, 300) check.eq(a.seq, "idle_b16", "the same name for as long as he stands")
		p.mode = Pack.mode_id("run") p.mseq, p.t0 = p.mseq + 1, now a = play(p, 8) check.eq(a.base, "run")
		p.mode = Pack.mode_id("idle") enter(p, nil) a = play(p, 8) check.eq(a.base, "idle") check.eq(a.seq ~= "idle_b16", true, "KH2's own again")
	end
end)

check.run("a late joiner sees the frame the others see", function()
	local p = sora() me = sora()
	enter(p, "cheer") now = now + 10 local a = play(p, 1)
	check.eq(a.base, "gs_cheer") check.near(a.frame, 40 + ((now - p.t0) * 60 - 40) % 60, 2)
end)

check.run("a model of a build from before the gestures, or a build that lacks this one: he stands, one log line each", function()
	for _, c in ipairs({ { true, "sit", "hi" }, { false, "cheer", "victory" } }) do
		local p = sora() me = c[1] and p or sora()
		p.lacks["gs_" .. c[2]] = true
		logs = {} enter(p, c[2])
		for _ = 1, 50 do check.eq(play(p, 1).base, "idle") end
		enter(p, c[3]) for _ = 1, 50 do check.eq(play(p, 1).base, "idle") end
		check.eq(#logs, 2) check.eq(logs[1]:find("gs_" .. c[2], 1, true) ~= nil, true)
		enter(p, "look") check.eq(play(p, 8).base, "gs_look", "the others still play")
	end
end)

check.run("sh_sheath.lua: the Keyblade is not drawn while the gesture and his getting up last, and is there again after", function()
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_sheath.lua"))()
	local p = sora() function p:GetNW2Bool(_, d) return d end
	check.eq(KH2Sora.KbAway(p), false)
	enter(p, "crouch") check.eq(KH2Sora.KbAway(p), true) enter(p, "crouch", true) check.eq(KH2Sora.KbAway(p), true)
	enter(p, nil) check.eq(KH2Sora.KbAway(p), false)
	enter(p, "sit") p.mode = Pack.mode_id("run") check.eq(KH2Sora.KbAway(p), false, "a number left over in another mode is none")
end)
