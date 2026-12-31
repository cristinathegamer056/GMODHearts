-- cl_boss.lua's live-test camera (plan 3 Task 7, debug only, client ConVar kh2sora_debug_boss_view, default 0): a view
-- on the nearest boss, so screenshots show him whatever the fighters do. Small GMod stubs, no KH2 data.
local check = require("lib.check")

local hooks, cv = {}, { kh2sora_debug_boss_view = "0", kh2sora_debug_boss_view_dist = "300",
	kh2sora_debug_boss_view_yaw = "0", kh2sora_debug_boss_view_up = "40" }
local made = {}
_G.CreateClientConVar = function(n, def)
	made[n] = def
	if cv[n] == nil then cv[n] = def end
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return cv[n] end }
end
-- boss fix wave B7: the test camera needs the host's kh2sora_debug_tools (as cl_gunpose.lua's test tools)
local tools = { v = "1" }
_G.GetConVar = function(n)
	if n == "kh2sora_debug_tools" then return { GetBool = function() return (tonumber(tools.v) or 0) ~= 0 end } end
	return nil
end
local ct = 0
local frameNo = 0
_G.FrameNumber = function() return frameNo end
_G.CurTime = function() return ct end
_G.RealTime = function() return 0 end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
local V = {}
V.__index = V
local function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function V:DistToSqr(b) local d = self - b; return d.x * d.x + d.y * d.y + d.z * d.z end
function V:Angle() return { p = 0, y = math.deg(math.atan2(self.y, self.x)), r = 0, dir = self } end
_G.Vector = Vector
_G.Angle = function(p, y, r)
	return { p = p, y = y, r = r, Forward = function() return Vector(math.cos(math.rad(y)), math.sin(math.rad(y)), 0) end }
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.file = { Exists = function() return false end }
_G.net = { Receive = function() end, ReadUInt = function() return 0 end }
local me = { pos = Vector(0, 0, 0), nw2 = {}, yaw = 0 }
function me:GetPos() return self.pos end
-- plan 4 Task 7b: the hold's NW2 vars (sv_boss.lua) and his facing
function me:GetNW2Int(k, d) local v = self.nw2[k] if v == nil then return d end return v end
me.GetNW2Float, me.GetNW2String, me.GetNW2Entity, me.GetNW2Bool = me.GetNW2Int, me.GetNW2Int, me.GetNW2Int, me.GetNW2Int
me.GetNW2Vector = me.GetNW2Int
function me:Alive() return true end
function me:GetYaw() return self.yaw end
local wallAt -- plan 4 Task 7b: a wall the held view's line hits (x), nil = none
_G.util = { TraceLine = function(t)
	if wallAt and (t.start.x - wallAt) * (t.endpos.x - wallAt) < 0 then
		local f = (t.start.x - wallAt) / (t.start.x - t.endpos.x)
		return { Hit = true, HitPos = t.start + (t.endpos - t.start) * f, HitNormal = Vector(t.start.x < wallAt and -1 or 1, 0, 0) }
	end
	return { Hit = false }
end }
_G.MASK_SOLID_BRUSHONLY = 1
_G.LocalPlayer = function() return me end
local boss = { pos = Vector(1000, 0, 0), yaw = 90 }
function boss:GetPos() return self.pos end
function boss:GetAngles() return Angle(0, self.yaw, 0) end
local list = { boss }
_G.ents = { FindByClass = function(c) return c == "kh2sora_boss" and list or {} end }
_G.KH2Sora = { Log = function() end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()

check.run("Task 7: boss view off by default: no view", function()
	check.eq(made.kh2sora_debug_boss_view, "0")
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil)
	check.eq(KH2Sora.BossViewOn(), false)
end)

check.run("Task 7: boss view on: dist u in front of him (yaw from his facing), up, looking at him; wins over the KH2 camera", function()
	cv.kh2sora_debug_boss_view = "1"
	local v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.near(v.origin.x, 1000, 1e-6); check.near(v.origin.y, 300, 1e-6); check.near(v.origin.z, 40 + 50, 1e-6)
	check.eq(v.drawviewer, true)
	check.near(v.angles.y, -90, 1e-6, "looks back at him")
	check.eq(KH2Sora.BossViewOn(), true)
	cv.kh2sora_debug_boss_view_yaw = "180"
	v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.near(v.origin.y, -300, 1e-6, "behind him")
	list = {}
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil, "no boss: no view")
	check.eq(KH2Sora.BossViewOn(), false)
end)

check.run("B7: kh2sora_debug_tools 0 = no test camera even with kh2sora_debug_boss_view 1", function()
	list = { boss }
	cv.kh2sora_debug_boss_view, cv.kh2sora_debug_boss_view_yaw = "1", "0"
	check.eq(KH2Sora.BossViewOn(), true, "tools 1: on")
	tools.v = "0"
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil)
	check.eq(KH2Sora.BossViewOn(), false, "the KH2 camera keeps the view")
	tools.v = "1"
end)

-- plan 4 Task 8 (blend-turn.md Fix 3a): the test camera above sits at his facing + yaw, so his turns never show as turns
-- (the world swings round him). kh2sora_debug_boss_view_fixed 1 = the camera's yaw fixed in the world
-- (kh2sora_debug_boss_view_yaw = a world yaw); 2 = behind the local Sora, looking at him. Still gated by debug_tools.
check.run("Task 8: view_fixed 1: camera yaw fixed in the world, whatever his facing", function()
	list = { boss }
	cv.kh2sora_debug_boss_view, cv.kh2sora_debug_boss_view_yaw, cv.kh2sora_debug_boss_view_fixed = "1", "0", "1"
	check.eq(made.kh2sora_debug_boss_view_fixed, "0", "off by default")
	boss.yaw = 90
	local v1 = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	boss.yaw = -80 -- a 170 deg snap
	local v2 = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.near(v1.origin.x, 1300, 1e-6, "world yaw 0: +x of him"); check.near(v1.origin.y, 0, 1e-6)
	check.near(v2.origin.x, v1.origin.x, 1e-6, "his turn does not move the camera"); check.near(v2.origin.y, v1.origin.y, 1e-6)
	check.near(v2.angles.y, v1.angles.y, 1e-6)
	tools.v = "0"
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil, "still needs debug_tools")
	tools.v = "1"
end)

check.run("Task 8: view_fixed 2: behind the local Sora, looking at him", function()
	list = { boss }
	cv.kh2sora_debug_boss_view, cv.kh2sora_debug_boss_view_fixed = "1", "2"
	me.pos = Vector(0, 0, 0)
	boss.yaw = 33
	local v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.near(v.origin.x, -300, 1e-6, "dist u behind Sora (away from him)"); check.near(v.origin.y, 0, 1e-6)
	check.near(v.origin.z, 40 + 50, 1e-6)
	check.near(v.angles.y, 0, 1e-6, "looking at him")
	cv.kh2sora_debug_boss_view_fixed = "0"
end)

-- plan 4 Task 7b (D-BOSS-21): held in his capture = the clash camera (GUESS framing: KH2's camera motion "00" / "80" / "10"
-- is not in the build) on the held player's own screen; the KH2 camera steps aside; gone with the hold
check.run("T7b: held = the clash view from his side, looking at the pair's middle; in front of a wall; gone when let go", function()
	cv.kh2sora_debug_boss_view = "0"
	list = { boss }
	boss.pos = Vector(200, 0, 0)
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil, "free: no view")
	me.nw2.kh2sora_cap, me.nw2.kh2sora_boss, me.nw2.kh2sora_capcam = 253, boss, "00"
	me.nw2.kh2sora_capseq, me.nw2.kh2sora_caplen, me.nw2.kh2sora_capt, me.nw2.kh2sora_capon = "roxas_cap253", 600, 10, 10
	ct = 10
	check.eq(KH2Sora.BossViewOn(), false, "not before the boss is drawn there")
	ct = 10.2
	check.eq(KH2Sora.BossViewOn(), true, "held: the KH2 camera steps aside")
	check.eq(KH2Sora.BossHoldView(), true, "and starts anew after it (cl_camera.lua)")
	local v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.eq(v ~= nil, true, "a view")
	check.eq(v.drawviewer, true, "he is drawn")
	check.eq(v.origin.x < 100, true, "from his side of the pair")
	check.eq(math.abs(v.origin.y) > 100, true, "off the line between them (a side view)")
	check.eq(hooks["CalcView/kh2sora_boss_view"]({}, Vector(), Angle(0, 0, 0), 90), nil, "another player: not his view")
	wallAt = 0 -- the eye would be at x -8 (look x 100)
	v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.eq(v.origin.x > 0, true, "pulled in front of the wall: " .. v.origin.x)
	wallAt = nil
	-- the pair's middle is made from where both are DRAWN: the held one's place of the hold, not where the engine has him
	me.nw2.kh2sora_capat = Vector(0, 40, 0)
	KH2Sora.BossHold(me)
	ct = 10.4
	local at = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	me.pos = Vector(-300, 0, 0)
	v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
	check.near(v.origin.x, at.origin.x, 1e-6); check.near(v.origin.y, at.origin.y, 1e-6)
	me.pos = Vector(0, 0, 0)
	me.nw2.kh2sora_cap = 0
	check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90), nil, "let go: the view ends")
	check.eq(KH2Sora.BossViewOn(), false)
	me.nw2 = {}
end)

check.run("held by an ordinary enemy: the same view of the two, and its own table's camera; gone with it", function()
	local function k(v) return { { 0, 2, v, 0, 0 } } end
	local shot = { k(0), k(100), k(-254), k(0), k(100), k(0), k(21), k(41.54) }
	local gl, m = KH2Sora.GenLoad, { pos = Vector(300, 0, 0), yaw = 0, GetPos = boss.GetPos, GetAngles = boss.GetAngles, GetBossName = function() return "mobcam" end, kh2sora_mob = true }
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_mobcam.lua" and { motions = {}, cams = { ["80"] = { len = 60, ease = true, shots = { { 0, 60, shot } } } } } or nil end }
	me.pos, me.yaw = Vector(0, 0, 0), 0
	me.nw2 = { kh2sora_mob = m, kh2sora_cap = 252, kh2sora_capseq = "mobcam_cap252", kh2sora_caplen = 600, kh2sora_capt = 20, kh2sora_capon = 20, kh2sora_capat = Vector(0, 0, 0) }
	local function v() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
	KH2Sora.CameraOn = function() return true end
	ct = 20.5
	check.eq(v() ~= nil, true, "our side view"); check.eq(v().angles.r ~= -21, true)
	me.nw2.kh2sora_cam = require("kh2sora.core.bosscmd").cam_text({ t = 21, x = 500, y = 40, z = 0, yaw = 90, name = "80" })
	ct = 21.5; check.eq(v().angles.r, -21, "its camera motion"); check.near(v().origin.x, 500, 1e-6)
	ct = 22.1; KH2Sora.BossCamLast()
	m.removed = true; check.eq(v(), nil)
	me.nw2, KH2Sora.GenLoad, KH2Sora.CameraOn = {}, gl, nil
end)

-- bossodd work: his own camera motion (gen cams) instead of our side view. Its clock is its own: it goes on after he is let go (KH2: evtp 0xB)
check.run("a build with his camera motions: that camera, from its own start to its own end, only on the held one's screen", function()
	local function k(v) return { { 0, 2, v, 0, 0 } } end
	local shot = { k(0), k(100), k(-254), k(0), k(100), k(0), k(21), k(41.54) } -- 100 u behind him
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_camtest.lua" and { motions = {}, cams = { ["80"] = { len = 120, ease = true, shots = { { 0, 120, shot } } } } } or nil end }
	boss.GetBossName = function() return "camtest" end
	boss.pos, me.pos, me.yaw = Vector(300, 0, 0), Vector(0, 0, 0), 0
	me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 253, kh2sora_capseq = "roxas_cap253", kh2sora_caplen = 600, kh2sora_capt = 50, kh2sora_capon = 50,
		kh2sora_capat = Vector(0, 0, 0) }
	local function cam(t, name, cancel, ease) me.nw2.kh2sora_cam = require("kh2sora.core.bosscmd").cam_text({ t = t, x = 500, y = 40, z = 0, yaw = 90, name = name or "80", cancel = cancel, ease = ease }) end
	cam(50)
	local kh2cam = true
	KH2Sora.CameraOn = function(p) return p == me and kh2cam end
	ct = 50
	check.eq(KH2Sora.BossViewOn(), false, "not before it is drawn")
	ct = 50.5
	local function v() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
	local a = v()
	check.near(a.origin.x, 500, 1e-6, "from where he stood as it began"); check.near(a.origin.y, 40 - 100, 1e-6, "behind him"); check.eq(a.angles.r, -21)
	check.near(a.fov, 2 * math.deg(math.atan(math.tan(math.rad(20.77)) * 4 / 3)), 1e-9); check.eq(KH2Sora.BossHoldView(), true)
	check.eq(hooks["CalcView/kh2sora_boss_view"]({}, Vector(), Angle(0, 0, 0), 90), nil, "another player: not his view")
	me.nw2.kh2sora_cap = 0; me.pos = Vector(0, 900, 0)
	ct = 51.5; check.near(v().origin.y, -60, 1e-6, "let go: it runs on, where it was")
	local real = _G.util.TraceLine
	_G.util.TraceLine = function(t) check.near(t.start.z, 85 / 2.54, 1e-6); return { Hit = true, Fraction = 0.5, HitPos = t.start + (t.endpos - t.start) * 0.5, HitNormal = Vector(0, 1, 0) } end
	check.eq(v().origin.y > -10 and v().origin.y < 40, true, "a wall half way: in front of it, from his chest")
	_G.util.TraceLine = function(t) return { Hit = true, StartSolid = true, HitPos = t.start, HitNormal = Vector() } end
	check.eq(v(), nil, "no room at all: the KH2 camera"); check.eq(KH2Sora.BossViewOn(), false)
	_G.util.TraceLine = real
	ct = 52.1
	check.eq(v(), nil, "over after its 120 GFR"); check.eq(KH2Sora.BossViewOn(), false)
	local last = KH2Sora.BossCamLast()
	check.eq(last.ease, true); check.near(last.eye.x, 500, 1e-6); check.eq(last.roll, -21)
	check.eq(KH2Sora.BossCamLast(), nil, "told once")
	-- the script's camera_cancel(1): over at once, eased; another start is another camera
	cam(60); ct = 60.5; check.eq(v() ~= nil, true)
	cam(60, "80", 60.6, true); ct = 60.8; check.eq(v(), nil, "cancelled"); check.eq(KH2Sora.BossCamLast().ease, true)
	-- out of the fight: gone, no ease; a hold without a camera of his in the build: our own side view
	cam(70); ct = 70.5; check.eq(v() ~= nil, true)
	me.nw2.kh2sora_boss = false; check.eq(v(), nil); check.eq(KH2Sora.BossCamLast(), nil)
	me.nw2.kh2sora_boss = boss; cam(80, "77")
	me.nw2.kh2sora_cap, me.nw2.kh2sora_capt, me.nw2.kh2sora_capon, ct = 254, 80, 80, 80.5
	me.nw2.kh2sora_capseq = "roxas_cap254"
	check.eq(v() ~= nil, true); check.eq(KH2Sora.BossHoldView(), true); check.eq(v().angles.r ~= -21, true)
	-- the KH2 camera is off (first person): his camera only while he is held; with control comes his own view, though it has frames left
	kh2cam = false
	cam(90)
	me.nw2.kh2sora_capt, me.nw2.kh2sora_capon, ct = 90, 90, 90.5
	check.eq(v().angles.r, -21, "held: the event's camera, also in first person")
	me.nw2.kh2sora_cap, me.nw2.kh2sora_capon, ct = 0, 91, 91.2
	check.eq(v(), nil, "free: his own view"); check.eq(KH2Sora.BossViewOn(), false); check.eq(KH2Sora.BossHoldView(), false)
	kh2cam = true
	check.eq(v(), nil, "and it does not come back"); check.eq(KH2Sora.BossCamLast(), nil, "nothing to ease from")
	-- its start is known before he is drawn held (the hold's values come apart): not lost
	kh2cam = false
	cam(100); ct = 100.5
	check.eq(v(), nil, "not held yet")
	me.nw2.kh2sora_cap, me.nw2.kh2sora_capt, me.nw2.kh2sora_capon = 253, 100, 100
	me.nw2.kh2sora_capseq = "roxas_cap253"
	check.eq(v().angles.r, -21, "held now")
	-- two keys a frame of his file apart (Data Axel plan Task 12b): at 144 pictures a second one and the same on the way, for 1/60 s
	shot[2] = { { 0, 2, 100, 0, 0 }, { 409, 2, 100, 0, 0 }, { 426, 2, 3000, 0, 0 }, { 1000, 2, 3000, 0, 0 } }
	kh2cam = true
	cam(110)
	me.nw2.kh2sora_capt, me.nw2.kh2sora_capon = 110, 110
	local seen, n = {}, 0
	for i = 30, 170 do
		ct = 110 + i / 144
		local z = v().origin.z * 2.54
		if z > 150 and z < 2950 then n = n + 1; seen[math.floor(z + 0.5)] = true end
	end
	local k2 = 0; for _ in pairs(seen) do k2 = k2 + 1 end
	check.eq(k2, 1, "one picture"); check.eq(n >= 1 and n <= 3, true, n .. " pictures")
	me.nw2, boss.GetBossName, KH2Sora.GenLoad, KH2Sora.CameraOn = {}, nil, nil, nil
end)

-- Data Axel plan Task 7: camera_watch (EXE). No picture of its own: the KH2 camera looks at him (cl_camera.lua), so neither the side view nor
-- an event's camera has the screen
check.run("watch: while he is held the KH2 camera keeps the screen and looks at the boss's middle; not free, not before it is drawn, not without it", function()
	boss.pos, me.pos, me.yaw, list = Vector(300, 0, 0), Vector(0, 0, 0), 0, { boss }
	boss.WorldSpaceCenter = function(s) return s.pos + Vector(0, 0, 36) end
	local on = true
	KH2Sora.CameraOn = function(p) return p == me and on end
	local function v() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
	me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 252, kh2sora_capseq = "axel_cap252", kh2sora_caplen = 600, kh2sora_capt = 200, kh2sora_capon = 200, kh2sora_capat = Vector(0, 0, 0) }
	ct = 200.5
	check.eq(KH2Sora.BossWatch(), nil, "Roxas' holds: never asked for"); check.eq(v() ~= nil, true); check.eq(KH2Sora.BossViewOn(), true)
	me.nw2.kh2sora_watch = 200
	local at = KH2Sora.BossWatch()
	check.near(at.x, 300, 1e-6); check.near(at.z, 36, 1e-6)
	check.eq(v(), nil, "no picture of this file's"); check.eq(KH2Sora.BossViewOn(), false); check.eq(KH2Sora.BossHoldView(), false)
	boss.pos = Vector(340, 20, 60); check.near(KH2Sora.BossWatch().x, 340, 1e-6, "it follows him")
	on = false; check.eq(v() ~= nil, true, "without the KH2 camera (first person): the side view, as for every hold"); on = true
	-- its end as sv_boss.lua sends it: all in one tick, before that moment is drawn. He is held on the screen until then, and so is the watch
	local late = ct - KH2Sora.BossDrawnTime()
	check.eq(late > 0.01, true)
	me.nw2.kh2sora_watch, me.nw2.kh2sora_cap, me.nw2.kh2sora_capon, me.nw2.kh2sora_capseq, me.nw2.kh2sora_caplen, me.nw2.kh2sora_capt = 0, 0, 201, "", 0, 0
	local held, free = 0, 0
	for k = 0, 40 do
		ct = 201 + k * late / 20
		check.eq(v(), nil, "no side view at " .. ct); check.eq(KH2Sora.BossHoldView(), false, "so the field camera goes on, it does not start anew")
		if KH2Sora.BossDrawnTime() < 201 - 1e-6 then held = held + 1; check.eq(KH2Sora.BossWatch() ~= nil, true, "still on him at " .. ct)
		elseif KH2Sora.BossDrawnTime() > 201 + 1e-6 then free = free + 1; check.eq(KH2Sora.BossWatch(), nil) end
	end
	check.eq(held > 5 and free > 5, true, held .. " / " .. free)
	-- his next hold without a watch: the side view. An old value that is still here is not this hold's
	local function hold(t, watch) me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 254, kh2sora_capseq = "axel_cap254", kh2sora_caplen = 600, kh2sora_capt = t, kh2sora_capon = t,
		kh2sora_capat = Vector(0, 0, 0), kh2sora_watch = watch } end
	hold(210, 200); ct = 210.5; check.eq(KH2Sora.BossWatch(), nil); check.eq(v() ~= nil, true)
	-- camera_reset in the middle of a hold: the watch ends on its drawn moment, and the field camera keeps the screen
	hold(220, 220); ct = 220.5; check.eq(KH2Sora.BossWatch() ~= nil, true)
	me.nw2.kh2sora_watch, me.nw2.kh2sora_camreset = 0, 221
	local was = 0
	for k = 0, 40 do
		ct = 221 + k * late / 20
		check.eq(v(), nil, "reset: no side view at " .. ct); check.eq(KH2Sora.BossHoldView(), false)
		if KH2Sora.BossWatch() then was = was + 1; check.eq(KH2Sora.BossDrawnTime() < 221, true) elseif k < 40 then check.eq(KH2Sora.BossDrawnTime() > 221 - 1e-6, true) end
	end
	check.eq(was > 5, true)
	me.nw2.kh2sora_watch = 222; ct = 222.5; check.eq(KH2Sora.BossWatch() ~= nil, true, "asked for again in the same hold")
	-- one asked for in the middle of a hold: from its own drawn moment on
	hold(230, 0); ct = 230.5; check.eq(v() ~= nil, true)
	me.nw2.kh2sora_watch = 230.5; check.eq(KH2Sora.BossWatch(), nil, "its frame is not drawn yet"); ct = 230.8; check.eq(KH2Sora.BossWatch() ~= nil, true)
	me.nw2, KH2Sora.CameraOn, boss.WorldSpaceCenter = {}, nil, nil
	check.eq(KH2Sora.BossWatch(), nil)
end)

-- Sephiroth: his files have no such cameras (DATA N_HB630.a.us: none), and while Sora waits for the blow (252) his script asks for no watch (FOOTAGE P3 3.9 to 4.1 s: the picture stays as it is)
check.run("a build that knows his files have no cameras: every hold is the KH2 camera's, with and without a watch; an old build: our side view", function()
	boss.pos, me.pos, me.yaw, list = Vector(300, 0, 0), Vector(0, 0, 0), 0, { boss }
	boss.WorldSpaceCenter = function(s) return s.pos + Vector(0, 0, 36) end
	local tables = { nocams = { motions = {}, cams = {} }, oldcams = { motions = {} } }
	KH2Sora.GenLoad = { read = function(_, p) return tables[p:match("boss_(%w+)%.lua")] end }
	for i, name in ipairs({ "nocams", "oldcams" }) do
		local side, t0 = name == "oldcams", 240 + 10 * i -- (each a hold of its own)
		boss.GetBossName = function() return name end
		me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 252, kh2sora_capseq = name .. "_cap252", kh2sora_caplen = 600, kh2sora_capt = t0, kh2sora_capon = t0, kh2sora_capat = Vector(0, 0, 0) }
		KH2Sora.CameraOn = function() return true end
		ct = t0 + 0.5; check.eq(KH2Sora.BossHold(me) ~= nil, true); check.eq(KH2Sora.BossViewOn(), side, name)
		check.eq(hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) ~= nil, side)
		me.nw2.kh2sora_watch = t0 + 0.6; ct = t0 + 1
		check.eq(KH2Sora.BossViewOn(), false); check.eq(KH2Sora.BossWatch() ~= nil, true); KH2Sora.CameraOn = nil
		me.nw2 = {}
	end
	boss.GetBossName, KH2Sora.GenLoad, boss.WorldSpaceCenter = nil, nil, nil
end)

check.run("an event's camera started in the hold wins over the watch; one of the room's own frame is where the server says, not where he stands", function()
	local function k(v) return { { 0, 2, v, 0, 0 } } end
	local shot = { k(0), k(100), k(-254), k(0), k(100), k(0), k(0), k(41.54) } -- 100 u behind the middle
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_roomtest.lua" and { motions = {}, cams = { ["10"] = { len = 120, shots = { { 0, 120, shot } } } } } or nil end }
	boss.GetBossName, KH2Sora.CameraOn = function() return "roomtest" end, function() return true end
	boss.WorldSpaceCenter = function(s) return s.pos + Vector(0, 0, 36) end
	local cam = require("kh2sora.core.bosscmd").cam_text({ t = 300, x = 1000, y = -200, z = 8, yaw = 180, name = "10" })
	for _, at in ipairs({ Vector(0, 0, 0), Vector(900, 500, 0) }) do
		me.pos = at
		me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 254, kh2sora_capseq = "axel_cap254", kh2sora_caplen = 600, kh2sora_capt = 300, kh2sora_capon = 300, kh2sora_capat = at,
			kh2sora_cam = cam, kh2sora_watch = 300 }
		ct = 300.5
		local v = hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90)
		check.near(v.origin.x, 1100, 1e-3, "behind the middle: it looks along GMod -x"); check.near(v.origin.y, -200, 1e-3)
		check.eq(KH2Sora.BossHoldView(), true)
	end
	me.nw2, me.pos, boss.GetBossName, KH2Sora.GenLoad, KH2Sora.CameraOn, boss.WorldSpaceCenter = {}, Vector(0, 0, 0), nil, nil, nil, nil
end)

check.run("BossCamReset: once for each camera_reset, on its drawn moment; one from long ago is not made up for", function()
	me.nw2 = {}; ct = 400
	check.eq(KH2Sora.BossCamReset(), false)
	me.nw2.kh2sora_camreset = 400; check.eq(KH2Sora.BossCamReset(), false, "not drawn yet")
	ct = 400.3; check.eq(KH2Sora.BossCamReset(), true); check.eq(KH2Sora.BossCamReset(), false, "told once")
	me.nw2.kh2sora_camreset = 401; ct = 401.3; check.eq(KH2Sora.BossCamReset(), true, "the next one")
	me.nw2.kh2sora_camreset = 402; ct = 405; check.eq(KH2Sora.BossCamReset(), false, "another view had the screen meanwhile")
	ct = 402.3; check.eq(KH2Sora.BossCamReset(), false)
	me.nw2 = {}
end)

check.run("BossCamWarp: once for each camera_warp, on its drawn moment; BossNoControl: as the server says", function()
	me.nw2 = {}; ct = 400
	check.eq(KH2Sora.BossCamWarp(), false)
	me.nw2.kh2sora_camwarp = 400; check.eq(KH2Sora.BossCamWarp(), false, "not drawn yet")
	ct = 400.3; check.eq(KH2Sora.BossCamReset(), false); check.eq(KH2Sora.BossCamWarp(), true); check.eq(KH2Sora.BossCamWarp(), false, "told once")
	me.nw2.kh2sora_camwarp = 402; ct = 405; check.eq(KH2Sora.BossCamWarp(), false, "another view had the screen meanwhile")
	check.eq(KH2Sora.BossNoControl(), false)
	me.nw2.kh2sora_nocontrol = true; check.eq(KH2Sora.BossNoControl(), true)
	me.nw2 = {}
end)

check.run("review I4: the white is on the boss's drawn time, as the two it hides", function()
	local a
	KH2Sora.WhiteOver = function(x) a = x * 255 end
	_G.ScrW, _G.ScrH = function() return 1 end, function() return 1 end
	me.nw2 = { kh2sora_capwo = 20, kh2sora_capwon = 1, kh2sora_capwi = 0, kh2sora_capwin = 0 }
	ct = 20.02
	check.eq(KH2Sora.BossDrawnTime() < 20, true); hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, nil, "the whiteout's frame is not drawn yet")
	ct = 20.02 + (ct - KH2Sora.BossDrawnTime()); hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, 255)
	me.nw2 = { kh2sora_capwi = 30, kh2sora_capwin = 8 } -- the take-back's: a whitein alone
	a, ct = nil, 29; hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, nil); check.eq(KH2Sora.BossWhite, 0)
	ct = 30.2; hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, 255)
	me.nw2 = {}
end)

check.run("Sephiroth's, Saix's and Xigbar's white lies over the HUD too (KH2Sora.WhiteAdd); Roxas' and Axel's as ever", function()
	local a, asks = nil, {}
	KH2Sora.WhiteOver = function(x) a = x * 255 end
	_G.ScrW, _G.ScrH = function() return 1 end, function() return 1 end
	KH2Sora.WhiteAdd = function(id, fn) asks[id] = fn end
	list = { boss }
	for name, over in pairs({ sephiroth = true, axel = false, roxas = false, saix = true, xigbar = true }) do -- (D-BOSS-493)
		boss.GetBossName = function() return name end
		me.nw2 = { kh2sora_boss = boss, kh2sora_capwo = 520, kh2sora_capwon = 0 }
		a, ct = nil, 520.4; hooks["HUDPaint/kh2sora_boss_hold_white"]()
		check.eq(a, not over and 255 or nil, name); check.eq(asks.bosshold ~= nil, over, name)
		if over then check.eq(asks.bosshold(), 1) end
		me.nw2.kh2sora_capwo = 0; hooks["HUDPaint/kh2sora_boss_hold_white"](); asks.bosshold = nil
	end
	me.nw2, KH2Sora.WhiteAdd, boss.GetBossName = {}, nil, nil
end)

check.run("the white of the four new bosses' holds goes into what glass shows as well (D-BOSS-665); of the others' never", function()
	local a, n, was = 0, 0, _G.cam
	KH2Sora.WhiteOver = function() a = a + 1 end
	KH2Sora.SmearWhite = function(paint) n = n + 1 paint() end
	KH2Sora.WhiteAdd = function() end
	_G.cam = { Start2D = function() end, End2D = function() end }
	list = { boss }
	for name, into in pairs({ sephiroth = false, axel = false, roxas = false, saix = true, xigbar = true, xaldin = true, larxene = true }) do
		boss.GetBossName = function() return name end
		me.nw2, n = { kh2sora_boss = boss, kh2sora_capwo = 520, kh2sora_capwon = 0 }, 0
		ct = 520.4; hooks["HUDPaint/kh2sora_boss_hold_white"]() check.eq(n, into and 1 or 0, name)
		me.nw2.kh2sora_capwo = 0; hooks["HUDPaint/kh2sora_boss_hold_white"]() check.eq(n, into and 1 or 0, name .. ": no white")
	end
	me.nw2, KH2Sora.WhiteAdd, KH2Sora.SmearWhite, boss.GetBossName, _G.cam = {}, nil, nil, nil, was
end)

check.run("the trail of the Keyblade in a boss's hold: from his own file, by the motion's name", function()
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_keytest.lua" and { motions = {}, captures = { [253] = { key = { trail = { { 0, 44 } }, guard = {} } }, [252] = { key = { trail = {}, guard = {} } }, [254] = {} } } or nil end }
	check.eq(KH2Sora.BossHoldTrail("keytest_cap253")[1][2], 44); check.eq(KH2Sora.BossHoldTrail("keytest_cap252"), nil); check.eq(KH2Sora.BossHoldTrail("keytest_cap254"), nil)
	check.eq(KH2Sora.BossHoldTrail("a010"), nil); check.eq(KH2Sora.BossHoldTrail(nil), nil); check.eq(KH2Sora.BossHoldTrail("nobody_cap253"), nil)
	KH2Sora.GenLoad = nil
end)

-- D-BOSS-32: the fight's intro camera (core/bossintro.lua), mixed into the KH2 camera's own view (cl_camera.lua)
local clock, cursor, keys = 0, false, 0
_G.CurTime = function() return clock end
_G.vgui = { CursorVisible = function() return cursor end }
local gameui, startSolid = false, false
_G.gui = { IsGameUIVisible = function() return gameui end }
_G.IN_ATTACK, _G.IN_JUMP, _G.IN_BULLRUSH = 1, 2, 4194304
_G.MASK_SOLID = 3
_G.player_manager = nil
local hullFrac
_G.util.TraceHull = function() return { Hit = hullFrac ~= nil, Fraction = hullFrac or 1, StartSolid = startSolid } end
local function fighter(t0)
	return { nw2 = { kh2sora_introt = t0, kh2sora_boss = boss }, pos = Vector(400, 0, 0), hp = 100, form = 0, on = true,
		GetPos = me.GetPos, GetNW2Int = me.GetNW2Int, GetNW2Float = me.GetNW2Int, GetNW2String = me.GetNW2Int, GetNW2Entity = me.GetNW2Int,
		GetYaw = me.GetYaw, Alive = function(s) return s.on end, Health = function(s) return s.hp end,
		GetKS_form = function(s) return s.form end, KeyDown = function(_, k) return keys ~= 0 and k == keys end }
end
local base = { pos = { 500, 0, 80 }, ang = { 5, 180, 0 }, fov = 90 }
local function intro(from, to)
	local v, w
	for k = 0, math.floor((to - from) * 60 + 0.5) do clock = from + k / 60; frameNo = frameNo + 1; v, w = KH2Sora.BossIntroView(LocalPlayer(), base) end
	return v, w or 0
end
local was = me
local function as(t0)
	me = fighter(t0); cursor, keys, hullFrac, wallAt, gameui, startSolid = false, 0, nil, nil, false, false
	boss.pos, boss.yaw, boss.hp = Vector(0, 0, 0), 0, 1000
	return me
end
function boss:GetBossHp() return self.hp end

check.run("D-BOSS-32: setting on by default and saved; a fighter sees the shot, then his own view again; a watcher never", function()
	check.eq(made.kh2sora_boss_intro, "1")
	as(10)
	local v, w = intro(10, 12)
	check.near(w, 1, 1e-9); check.eq(v.pos[1] > 40 and v.pos[1] < 250, true, "in front of him"); check.eq(v.fov < 90, true)
	v, w = intro(12, 10 + 230 / 60 + 0.1)
	check.eq(v, base, "his own view untouched"); check.eq(w, 0)
	as(nil)
	check.eq(intro(20, 22), base, "a watcher")
end)

check.run("review I4: the shot ends when the wait's end is DRAWN, not a moment before", function()
	as(30)
	intro(30, 32)
	local late = clock - KH2Sora.BossDrawnTime()
	check.eq(late > 0.01, true)
	local v = intro(32, 30 + 230 / 60 + late - 0.02); check.eq(v ~= base, true, "his first act is not drawn yet")
	v = intro(30 + 230 / 60 + late + 0.01, 30 + 230 / 60 + late + 0.02); check.eq(v, base)
end)

check.run("D-BOSS-32: ends at once: dead, out of the ring, boss gone, a Drive, a menu, switched off; a press fades it", function()
	local t = 100
	for name, f in pairs({
		dead = function() me.on = false end, out = function() me.nw2.kh2sora_boss = nil end,
		drive = function() me.form = 1 end, capture = function() me.nw2.kh2sora_cap = 253 end, gamemenu = function() gameui = true end,
		menu = function() cursor = true end,
		off = function() cv.kh2sora_boss_intro = "0" end,
	}) do
		t = t + 50
		as(t); intro(t, t + 2)
		f()
		local v = intro(t + 2.02, t + 2.02)
		check.eq(v, base, name)
		cv.kh2sora_boss_intro = "1"
	end
	for _, k in ipairs({ IN_ATTACK, IN_JUMP, IN_BULLRUSH, "tap", "hp", "bosshp" }) do
		t = t + 50
		as(t); intro(t, t + 2)
		if k == "tap" then KH2Sora.BossIntroPress() elseif k == "hp" then me.hp = 90 elseif k == "bosshp" then boss.hp = 900 else keys = k end
		local _, w = intro(t + 2.02, t + 2.02)
		check.eq(w > 0.5, true, "no jump cut")
		check.eq(intro(t + 2.04, t + 2.4), base, "skipped: " .. k)
	end
end)

check.run("D-BOSS-32: a near wall pulls the shot in; no room = the normal camera, never a view inside a wall", function()
	as(1000); hullFrac = 0.6
	local v = intro(1000, 1002)
	local d = math.sqrt(v.pos[1] ^ 2 + v.pos[2] ^ 2)
	check.eq(d < 130 and d > 40, true, "pulled in: " .. d)
	as(1100); hullFrac = 0.1
	check.eq(intro(1100, 1102), base)
	as(1150); startSolid = true
	check.eq(intro(1150, 1152), base, "his chest is inside something")
end)

check.run("I1: the KH2 camera away for a while (a gun's shoulder view, a vehicle): his own view when it is back", function()
	as(1500); intro(1500, 1501.5)
	frameNo = frameNo + 30
	check.eq(intro(1502, 1502.1), base)
end)

check.run("N1: the fight ends or he goes out during the shot: the HUD is back in the same frame, and the end is logged", function()
	local lines, log = {}, KH2Sora.Log
	KH2Sora.Log = function(f, ...) lines[#lines + 1] = f:format(...) end
	as(1550); intro(1550, 1552)
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false, "hidden during the shot")
	me.nw2.kh2sora_introt, me.nw2.kh2sora_boss = 0, nil
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), nil, "at once, before the next view")
	check.eq(KH2Sora.BossIntroOn(me), true, "asked once more")
	check.eq(intro(1552.02, 1552.02), base)
	check.eq(lines[#lines], "BOSS intro end")
	check.eq(KH2Sora.BossIntroOn(me), false, "then no more")
	KH2Sora.Log = log
end)

check.run("M2: BossIntroOn: only a fighter with a start time is asked at all", function()
	as(1600); check.eq(KH2Sora.BossIntroOn(me), true)
	as(0); check.eq(KH2Sora.BossIntroOn(me), false)
	as(nil); check.eq(KH2Sora.BossIntroOn(me), false)
end)

-- seen live 2026-12-25: a Camera tool's view stayed away for the whole fight; the start time is only cleared at its end
check.run("BossIntroWants: from the start time on, before the shot runs too, until it is over; not for the rest of the fight", function()
	as(1650); check.eq(KH2Sora.BossIntroWants(me), true, "it has to be asked, or it would never begin")
	intro(1650, 1652); check.eq(KH2Sora.BossIntroWants(me), true)
	intro(1652, 1660); check.eq(KH2Sora.BossIntroWants(me), false); check.eq(KH2Sora.BossIntroOn(me), true, "the fight goes on")
	as(1700); check.eq(KH2Sora.BossIntroWants(me), true, "the next fight's")
	intro(1700, 1702); me.nw2.kh2sora_introt = 0
	check.eq(KH2Sora.BossIntroWants(me), true, "one that breaks off is asked once more"); intro(1702.1, 1702.1); check.eq(KH2Sora.BossIntroWants(me), false)
	as(nil); check.eq(KH2Sora.BossIntroWants(me), false)
end)

check.run("D-BOSS-32: something between the two cameras: a clean cut, no flight through the wall", function()
	as(1200); wallAt = 300 -- his own camera is at x 500, the shot nearer than 250
	for k = 0, 230 do
		clock = 1200 + k / 60; frameNo = frameNo + 1
		local v = KH2Sora.BossIntroView(me, base)
		check.eq(v == base or v.pos[1] < 300, true, "never in between: " .. v.pos[1])
	end
end)

check.run("D-BOSS-32: the HUD goes with the shot and comes back with the view", function()
	as(1300)
	intro(1300, 1302)
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false)
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudChat"), nil, "chat stays")
	intro(1302, 1304)
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), nil)
	as(1400); intro(1400, 1402); clock = 1402.5 -- the KH2 camera stopped asking (first person, a vehicle)
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), nil, "never stuck hidden")
	me = was
end)

-- ---------------------------------------------------------------- KH2's start scene on a fighter's screen (Data Axel plan Task 20; the made-up event of tests/lib/startcam.lua)
local I, U = require("kh2sora.core.bossintro"), require("kh2sora.core.units")
local gone
local function scene(t0, o)
	o = o or {}
	as(t0)
	local start = not o.old and require("lib.startcam")() or nil
	boss.pos, boss.GetBossName = Vector(U.khcm_to_u(350), 0, 0), function() return o.name or "opening" end
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_" .. boss.GetBossName() .. ".lua" and { motions = {}, start = start } or nil end }
	me.pos = Vector(0, 0, 0)
	me.nw2.kh2sora_intro = I.text(t0, 5, not o.stays and { 0, 0, 0 } or nil, 0)
	cv.kh2sora_screen_smear = nil
	gone = function() me, boss.GetBossName, KH2Sora.GenLoad = was, nil, nil end
end
local own = { pos = { -165, 0, 99 }, ang = { 11, 0, 0 }, fov = 85 }
local function at(t0, g) clock = t0 + g / 60 + (clock - KH2Sora.BossDrawnTime()); frameNo = frameNo + 1; return KH2Sora.BossIntroView(me, own) end

-- FOOTAGE P3, 4 s into Sephiroth's fight: the HUD is not there in the scene and comes in after it, each piece as on its first day (the numbers of the Drive gauge fly in, the menu builds up)
-- FOOTAGE Data Axel (1080p60, 28.2 to 28.7 s) and Data Roxas (retry of a lost fight): the same, the gauge slides in from the right, "MAX" turns into its place
check.run("D-BOSS-656: in the shots of Larxene's Merge the one it is about sees himself and her alone; cancelled or over: everybody at once; another boss's cameras hide nobody", function()
	local other, isp, gl, was, alive = { IsPlayer = function() return true end }, me.IsPlayer, KH2Sora.GenLoad, boss.GetBossName, me.Alive
	local function k(v) return { { 0, 2, v, 0, 0 } } end
	KH2Sora.GenLoad = { read = function(_, f) return f:find("gen/boss_%a+%.lua$") and { motions = {}, cams = { ["00"] = { len = 320, shots = { { 0, 320, { k(0), k(100), k(-254), k(0), k(100), k(0), k(0), k(41.54) } } } } } } or nil end }
	me.IsPlayer, me.Alive, KH2Sora.CameraOn, list = other.IsPlayer, function() return true end, function() return true end, { boss }
	local t0 = clock + 100
	for _, n in ipairs({ "larxene", "xigbar" }) do
		boss.GetBossName = function() return n end
		local function cam(cancel) me.nw2 = { kh2sora_boss = boss, kh2sora_cam = require("kh2sora.core.bosscmd").cam_text({ t = t0, x = 500, y = 40, z = 0, yaw = 90, name = "00", cancel = cancel }) } end
		local function v(g) clock = t0 + g / 60 + (clock - KH2Sora.BossDrawnTime()); hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90); return KH2Sora.BossAlone(other) end
		cam(); check.eq(v(-10), false); check.eq(v(10), n == "larxene", n); check.eq(v(310), n == "larxene"); clock, frameNo = clock + 0.4, frameNo + 1; check.eq(KH2Sora.BossAlone(other), n == "larxene", "a slow picture (D-BOSS-687)"); frameNo = frameNo + 3; check.eq(KH2Sora.BossAlone(other), false, "another view"); check.eq(v(321), false, "over")
		t0 = t0 + 100; cam(); check.eq(v(10), n == "larxene"); cam(t0 + 0.5); check.eq(v(31), false, "cancelled"); t0 = t0 + 100
	end
	me.nw2, me.IsPlayer, me.Alive, KH2Sora.GenLoad, KH2Sora.CameraOn, boss.GetBossName = {}, isp, alive, gl, nil, was
end)

check.run("start scene: the HUD is made anew as it comes back, once, after every boss's; also after a skip", function()
	local n = 0
	KH2Sora.HudAnew = function() n = n + 1 end
	scene(2700, { name = "sephiroth" }); at(2700, 1); at(2700, 150); at(2700, 299); check.eq(n, 0, "hidden")
	check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false)
	at(2700, 300.5); check.eq(n, 1); check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), nil); at(2700, 301); at(2700, 400); check.eq(n, 1, "once")
	scene(2720, { name = "sephiroth" }); at(2720, 1); at(2720, 50); KH2Sora.BossIntroPress(); for g = 51, 80 do at(2720, g) end; check.eq(n, 2, "skipped")
	for i, name in ipairs({ "axel", "roxas" }) do
		local t0 = 2720 + 20 * i
		scene(t0, { name = name }); at(t0, 1); at(t0, 299); check.eq(n, 1 + i, name .. ": hidden"); at(t0, 300.5); at(t0, 310); check.eq(n, 2 + i, name)
	end
	for i, name in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do -- FOOTAGE sx_ap 159.35, lx_ap 169.3, xl_ps_4140 4356.2, xi_ps 3883.0: the same
		local t0 = 2760 + 6 * i; check.eq(require("kh2sora.core.bossgen").HUD_ANEW[name], true, name)
	end
	scene(2790, { name = "somebody" }); at(2790, 1); at(2790, 299); at(2790, 300.5); at(2790, 310); check.eq(n, 4, "no row: simply there")
	KH2Sora.HudAnew = nil; gone()
end)

check.run("start scene: KH2's shots from its first frame, in the frame of the place he was put on; it ends in his own view without a jump", function()
	scene(2000)
	clock = 2000
	local v, w = at(2000, 0.2)
	check.eq(w, 1, "a cut, no easing in"); check.near(v.pos[2], U.khcm_to_u(100), 1e-3, "x 100 to his left"); check.near(v.pos[1], U.khcm_to_u(100), 1e-3); check.near(v.pos[3], U.khcm_to_u(150), 1e-3)
	check.near(v.ang[3], -5, 1e-6, "its roll"); check.near(v.fov, 2 * math.deg(math.atan(math.tan(math.rad(41.5) / 2) * 4 / 3)), 1e-6)
	for g, n in pairs({ [79] = 2, [100] = 2, [120] = 3, [170] = 4, [220] = 5, [260] = 6 }) do
		scene(2000 + g); v = at(2000 + g, 0.2); v = at(2000 + g, g); check.near(v.pos[2], U.khcm_to_u(100 * n), 1e-3, "shot " .. n)
	end
	scene(2500); at(2500, 1)
	local last = at(2500, 282)
	for g = 282.5, 299.9, 0.5 do
		v = at(2500, g)
		for k = 1, 3 do check.eq(math.abs(v.pos[k] - last.pos[k]) < 25, true, "no jump at " .. g) end
		last = v
	end
	check.near(last.pos[1], own.pos[1], 1); check.near(last.pos[3], own.pos[3], 1); check.near(last.fov, own.fov, 1)
	check.eq(at(2500, 300.1), own, "control")
	gone()
end)

check.run("start scene: the screen: black, white, away; never after he skipped it, never for a watcher; the trail at the end goes with its own switch", function()
	local hook_, blur = hooks["RenderScreenspaceEffects/kh2sora_bossintro"], {}
	_G.DrawMotionBlur = function(a, d) blur[#blur + 1] = d; check.eq(a > 0 and a <= 1, true) end
	_G.FrameTime = function() return 1 / 60 end
	scene(3000); at(3000, -4); local b0, d0 = KH2Sora.BossIntroFade(); check.eq(b0, 1); check.eq(d0, true, "black from the first moment")
	at(3000, 40); check.eq((KH2Sora.BossIntroFade()), nil)
	at(3000, 78.5); local a, dark = KH2Sora.BossIntroFade(); check.eq(a, 1); check.eq(dark, true)
	at(3000, 80.5); a, dark = KH2Sora.BossIntroFade(); check.eq(a, 1); check.eq(dark, false)
	at(3000, 90); check.eq((KH2Sora.BossIntroFade()), nil); hook_(); check.eq(#blur, 0)
	at(3000, 199); KH2Sora.BossIntroPress(); at(3000, 200.5); check.eq((KH2Sora.BossIntroFade()), nil, "skipped"); at(3000, 290); hook_(); check.eq(#blur, 0)
	scene(3100); at(3100, 10); at(3100, 290); hook_(); check.eq(#blur, 1); at(3100, 301); hook_(); check.eq(#blur, 2, "just past the end"); at(3100, 305); hook_(); check.eq(#blur, 2)
	scene(3200); at(3200, 10); cv.kh2sora_screen_smear = "0"; local get = GetConVar
	_G.GetConVar = function(n) return n == "kh2sora_screen_smear" and { GetBool = function() return false end } or get(n) end
	at(3200, 290); hook_(); check.eq(#blur, 2, "kh2sora_screen_smear 0"); _G.GetConVar = get
	scene(3300); at(3300, 10); cursor = true; at(3300, 100); cursor = false; at(3300, 290); hook_(); check.eq(#blur, 2, "a menu ended the scene: no trail either")
	me.nw2.kh2sora_introt = 0; check.eq((KH2Sora.BossIntroFade()), nil)
	-- a build with KH2's own trail (D-BOSS-162): cl_bosstrail.lua asks, and there is no even blur
	local make = require("lib.startcam")
	package.loaded["lib.startcam"] = function() local s = make(); s.trail = { sides = 4, across = -0.8, into = -0.4, rings = { { 1, 5, 0 }, { 2, 4, 1 } }, steps = { { 0, 1 } } }; return s end
	scene(3400, { name = "trailed" }); check.eq(KH2Sora.BossTrail(), nil, "not begun"); at(3400, 10); at(3400, 290)
	local s, g, t0 = KH2Sora.BossTrail(); check.eq(s ~= nil and s.trail.sides, 4); check.near(g, 290, 1e-3); check.eq(t0, 3400); hook_(); check.eq(#blur, 2)
	KH2Sora.BossIntroPress(); at(3400, 291); check.eq(KH2Sora.BossTrail(), nil, "skipped")
	-- D-BOSS-492: told before it begins, and set right by his first frame: black until then, and everything on the later time
	scene(3500, { name = "trailed" }); me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 3500.1333, I.text(3500.1333, 5, { 0, 0, 0 }, 0)
	at(3500, 1); a, dark = KH2Sora.BossIntroFade(); check.eq(a, 1); check.eq(dark, true); check.eq(KH2Sora.BossIntroHolds(), true)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 3500.2333, I.text(3500.2333, 5, { 0, 0, 0 }, 0)
	at(3500, 9); a = KH2Sora.BossIntroFade(); check.eq(a, 1); at(3500, 60); check.eq((KH2Sora.BossIntroFade()), nil)
	at(3500, 300); s, g, t0 = KH2Sora.BossTrail(); check.near(t0, 3500.2333, 1e-6); check.near(g, 286, 1e-2)
	package.loaded["lib.startcam"] = make
	gone(); _G.DrawMotionBlur = nil
end)

-- (seen in the game, Task 13: for one picture the boss is there without his own functions, and that decided for our own shot: no black, the HUD over KH2's first shot)
check.run("start scene: his entity comes a picture before his name: black, and then KH2's scene, not ours", function()
	for i, name in ipairs({ false, function() return "" end }) do
		scene(3400 + i * 100); local t0, real = 3400 + i * 100, boss.GetBossName
		boss.GetBossName = name or nil
		local _, w = at(t0, 1); check.eq(w, 0); local a, dark = KH2Sora.BossIntroFade(); check.eq(a, 1); check.eq(dark, true)
		boss.GetBossName = real
		_, w = at(t0, 2); check.eq(w, 1, "a cut: KH2's"); check.eq((KH2Sora.BossIntroFade()), 1); check.eq(KH2Sora.BossIntroHolds(), true)
		at(t0, 40); check.eq((KH2Sora.BossIntroFade()), nil)
	end
	gone()
end)

check.run("start scene: black until his room is built, with KH2's scene running under it", function()
	local loads = true
	KH2Sora.ArenaLoads = function() return loads end
	scene(3700); local _, w = at(3700, 1); check.eq(w, 1); at(3700, 35); check.eq((KH2Sora.BossIntroFade()), 1); check.eq(KH2Sora.BossIntroHolds(), true)
	loads = false; at(3700, 36); at(3700, 51); check.near((KH2Sora.BossIntroFade()), 0.5, 0.04); at(3700, 70); check.eq((KH2Sora.BossIntroFade()), nil)
	KH2Sora.ArenaLoads = nil
	loads = true; KH2Sora.BossWallLoads = function() return loads end
	scene(3800); at(3800, 1); at(3800, 35); check.eq((KH2Sora.BossIntroFade()), 1, "and for the wall of fire")
	KH2Sora.BossWallLoads = nil; gone()
end)

check.run("start scene: a build of his without it, or a fighter for whom there was no place: our own shot, as long as the scene", function()
	for i, o in ipairs({ { old = true, name = "oldbuild" }, { stays = true } }) do
		local t0 = 4000 + i * 100
		scene(t0, o); boss.pos = Vector(0, 0, 0)
		local v, w = at(t0, 0.2); check.eq(w < 0.1, true, "eases in")
		v, w = at(t0, 60); check.near(w, 1, 1e-9); check.eq(v.fov, I.FOV); check.near(v.ang[3], 0, 1e-9)
		v, w = at(t0, 240); check.eq(w > 0.9, true, "past the 230 GFR"); check.eq(at(t0, 301), own); check.eq((KH2Sora.BossIntroFade()), nil)
	end
	gone()
end)

check.run("start scene: his room's camera wall holds KH2's shots (D-BOSS-111, record 0x46), and it is no 'no room'", function()
	scene(5200, { name = "axel" })
	-- the ring's middle is to his right: the shot, 1 m to his left, would stand outside
	boss.GetRingR, boss.GetRingX, boss.GetRingY, boss.GetRingZ = function() return U.khcm_to_u(700) end, function() return 0 end, function() return -U.khcm_to_u(620) end, function() return 0 end
	local v = at(5200, 1); at(5200, 2)
	check.near(math.sqrt(v.pos[1] ^ 2 + (v.pos[2] + U.khcm_to_u(620)) ^ 2), U.khcm_to_u(675), 1e-3)
	boss.GetRingR, boss.GetRingX, boss.GetRingY, boss.GetRingZ = nil, nil, nil, nil
	gone()
end)

check.run("start scene: a wall before the camera: it stands at the wall; too near: his own view for that one shot", function()
	scene(5000); at(5000, 1); hullFrac = 0.7
	util.TraceHull = (function(real) return function(t) local r = real(t); r.HitPos = t.start + (t.endpos - t.start) * r.Fraction; return r end end)(util.TraceHull)
	local v = at(5000, 120); check.near(v.pos[2], U.khcm_to_u(300) * 0.7, 1e-3)
	hullFrac = 0.2; v = at(5000, 170); check.near(v.pos[1], own.pos[1], 1e-9); check.eq(v.fov, own.fov); hullFrac = nil
	scene(5050); hullFrac = 0.2; at(5050, 1); KH2Sora.BossIntroPress(); at(5050, 2); at(5050, 30); hullFrac = nil
	scene(5070); check.near(at(5070, 1).pos[2], U.khcm_to_u(100), 1e-3, "the next fight judges its shots anew")
	scene(5000); at(5000, 160); hullFrac = 0.2; at(5000, 170); at(5000, 120); hullFrac = 0.2; at(5000, 170); hullFrac = nil
	v = at(5000, 180); check.near(v.pos[1], own.pos[1], 1e-9, "for the whole shot"); v = at(5000, 210); check.near(v.pos[2], U.khcm_to_u(500), 1e-3, "the next one is his again")
	gone()
end)

check.run("start scene: he has no control while its pictures run for him; free in the moment of his skip, death, a menu, the fight's end; not held with the setting off, by our own shot or in first person", function()
	local held = KH2Sora.BossIntroHolds
	local function begin(t0, o) scene(t0, o); at(t0, 1); at(t0, 20) end
	begin(6000); check.eq(held(), true); at(6000, 299); check.eq(held(), true); at(6000, 300.5); check.eq(held(), false)
	begin(6100); KH2Sora.BossIntroPress(); check.eq(held(), false, "before the next picture"); at(6100, 21); check.eq(held(), false); at(6100, 60); check.eq(held(), false)
	begin(6200); me.on = false; check.eq(held(), false, "dead")
	begin(6300); me.nw2.kh2sora_introt = 0; check.eq(held(), false, "out of the fight, or it is over")
	begin(6400); cursor = true; at(6400, 21); check.eq(held(), false, "a menu or the chat"); cursor = false; at(6400, 22); check.eq(held(), false, "for good")
	begin(6500); clock = clock + 0.3; check.eq(held(), false, "the KH2 camera is away: first person, a vehicle")
	for i, o in ipairs({ { stays = true }, { old = true, name = "oldbuild2" } }) do begin(6600 + i * 20, o); check.eq(held(), false) end
	cv.kh2sora_boss_intro = "0"; begin(6700); check.eq(held(), false); cv.kh2sora_boss_intro = "1"
	hullFrac = nil; begin(6800); hullFrac = 0.1; at(6800, 90); check.eq(held(), true, "a shot without room: his own view, but held"); hullFrac = nil
	gone()
end)

check.run("start scene: the caller with a menu still open: black and held, then the picture out of black; a menu to its end: his own view out of black, and free", function()
	local held = KH2Sora.BossIntroHolds
	local function fade() return (KH2Sora.BossIntroFade()) or 0 end
	scene(7000); cursor = true
	local _, w = at(7000, 1); check.eq(w, 0); check.eq(fade(), 1); check.eq(held(), true); at(7000, 90); check.eq(fade(), 1); check.eq(held(), true)
	KH2Sora.BossIntroPress(); check.eq(held(), true, "a key while the menu is open is no skip"); at(7000, 91)
	cursor = false; _, w = at(7000, 100); check.eq(w, 1); check.eq(fade(), 1); check.eq(held(), true); at(7000, 116); check.near(fade(), 0.5, 0.01)
	local a, dark = KH2Sora.BossIntroFade(); check.eq(dark, true); at(7000, 140); check.eq(fade(), 0)
	at(7000, 200.5); check.eq(fade(), 1, "the scene's own")
	scene(7100); cursor = true; at(7100, 1); at(7100, 215); check.eq(fade(), 1); check.eq(held(), false, "too late for it"); at(7100, 231); check.near(fade(), 0.5, 0.01)
	scene(7200); cursor = true; at(7200, 1); check.eq(held(), true); me.nw2.kh2sora_introt = 0; check.eq(held(), false); check.eq(fade(), 0, "the fight is gone")
	scene(7300); cursor = true; at(7300, 1); me.on = false; check.eq(held(), false); check.eq(fade(), 0, "dead")
	scene(7400); cursor = true; at(7400, 1); clock = clock + 0.3; check.eq(held(), false); check.eq(fade(), 0, "first person")
	scene(7500, { stays = true }); cursor = true; at(7500, 1); check.eq(held(), false); check.eq(fade(), 0, "our own shot")
	cv.kh2sora_boss_intro = "0"; scene(7600); cursor = true; at(7600, 1); check.eq(held(), false); check.eq(fade(), 0); cv.kh2sora_boss_intro = "1"
	cursor = false; gone()
end)

-- Sephiroth plan Task 6: a scene's camera in a room that is not round
check.run("a scene's camera is held by the room's own line for it, not only by the circle round all of it", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local edge, cam = {}, {}
	for k = 1, 72 do edge[k], cam[k] = 1300, k > 36 and 1400 or 2400 end -- (the rock is on the right)
	local e = { GetBossName = function() return "sephiroth" end, GetRingX = function() return 0 end, GetRingY = function() return 0 end, GetRingZ = function() return 0 end, GetRingR = function() return U(1525) end,
		GetRingYaw = function() return 0 end, GetRingEdge = function() return "" end }
	local look, right, left = Vector(0, 0, 50), Vector(0, -U(2000), 100), Vector(0, U(2000), 100)
	check.near(KH2Sora.BossRoomEye(e, look, right).y, -U(2000), 1e-6, "without the line: the circle, 2835")
	local text = Ring.edge_text(90, edge, cam); e.GetRingEdge = function() return text end
	local at = KH2Sora.BossRoomEye(e, look, right); check.near(at.y, -U(1395), 0.05); check.near(at.z, 85, 0.1)
	check.near(KH2Sora.BossRoomEye(e, look, left).y, U(2000), 1e-6)
	KH2Sora.ArenaMesh = function() return { { 1000, 0, 2000, 1000, 500, 2000, 1000, 500, -2000, 1000, 0, -2000 } } end -- (D-BOSS-515: KH2's faces are there: they, not the line)
	check.near(KH2Sora.BossRoomEye(e, look, left).y, U(995), 0.05); check.near(KH2Sora.BossRoomEye(e, look, right).y, -U(2000), 1e-6)
	KH2Sora.ArenaBodies = function() return { { 620, -900, -150, -700, -150, -700, 150, -900, 150 } } end -- (D-BOSS-600: what stands there is in KH2's faces already)
	check.near(KH2Sora.BossRoomEye(e, look, right).y, -U(2000), 1e-6)
	KH2Sora.ArenaMesh = nil
	check.near(KH2Sora.BossRoomEye(e, look, right).y, -U(695), 0.05, "a build without the faces: the body")
	KH2Sora.ArenaBodies = nil
end)

-- FOOTAGE (Final Mix, PS3: both Blocks of a whole fight): the player's own camera stays from the press to the white; DATA: Sephiroth's file has no camera motion
check.run("a boss whose file has no camera motion: a hold leaves the player's own KH2 camera alone; first person: the side view", function()
	local on, g = true, { motions = {}, cams = {} }
	KH2Sora.CameraOn = function(p) return p == me and on end
	KH2Sora.GenLoad = { read = function() return g end }
	boss.GetBossName = function() return "nocamtest" end
	boss.pos, me.pos, me.yaw, list = Vector(300, 0, 0), Vector(0, 0, 0), 0, { boss }
	local function v() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
	me.nw2 = { kh2sora_boss = boss, kh2sora_cap = 252, kh2sora_capseq = "sephiroth_cap252", kh2sora_caplen = 84, kh2sora_capt = 300, kh2sora_capon = 300, kh2sora_capat = Vector(0, 0, 0) }
	ct = 300.5
	check.eq(v(), nil); check.eq(KH2Sora.BossViewOn(), false); check.eq(KH2Sora.BossHoldView(), false)
	on = false; check.eq(v() ~= nil, true, "first person")
	me.nw2, boss.GetBossName, KH2Sora.GenLoad, KH2Sora.CameraOn = {}, nil, nil, nil
end)

-- Sephiroth plan Task 19: the entrance camera of ours in the place of KH2's (cl_bossmood.lua BossEntrance)
check.run("start scene: another camera for it: its eye, look point and angle; the scene's length, black, hold and walls stay; none: KH2's own shot", function()
	scene(8000); clock = 8000
	local asked, view = {}, { eye = Vector(100, 40, 60), look = Vector(100, 0, 60), roll = 0, fov = 61 }
	KH2Sora.BossEntrance = function(b, g, len) asked[#asked + 1] = { b, g, len }; return view end
	local v = at(8000, 0.2); check.eq(v.pos[2], 40); check.eq(v.fov, 61); check.near(v.ang[2], -90, 1e-6); check.eq(asked[1][1], boss); check.near(asked[1][2], 0.2, 1e-3); check.eq(asked[1][3], 300)
	check.eq(KH2Sora.BossIntroHolds(), true); check.eq((KH2Sora.BossIntroFade()) > 0.9, true, "out of black as ever"); check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false)
	at(8000, 301); scene(8020); hullFrac = 0.2; v = at(8020, 1); check.eq(v.fov, own.fov, "no room: his own view"); hullFrac = nil
	scene(8040); at(8040, 1); view = nil; v = at(8040, 100); check.near(v.pos[2], U.khcm_to_u(200), 1e-3, "KH2's")
	KH2Sora.BossEntrance = nil; gone()
end)

-- four members plan, G3: the view through Xigbar's scope (cl_boss_xigbar.lua has the view; here: its place among the others)
check.run("the scope goes before the script's camera that led to it, and nothing of that one is left; stick and KH2 camera go by it", function()
	local function k(v) return { { 0, 2, v, 0, 0 } } end
	local shot = { k(0), k(100), k(-254), k(0), k(100), k(0), k(21), k(41.54) }
	local gl, was = KH2Sora.GenLoad, KH2Sora.XigbarView
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_scopetest.lua" and { motions = {}, cams = { ["10"] = { len = 6000, shots = { { 0, 6000, shot } } }, ["20"] = { len = 60, shots = { { 0, 60, shot } } } } } or nil end }
	boss.GetBossName = function() return "scopetest" end
	boss.pos, me.pos, me.yaw, list = Vector(300, 0, 0), Vector(0, 0, 0), 0, { boss }
	KH2Sora.CameraOn = function() return true end
	local function cam(t, name) me.nw2.kh2sora_cam = require("kh2sora.core.bosscmd").cam_text({ t = t, x = 500, y = 40, z = 0, yaw = 90, name = name }) end
	local function v() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
	me.nw2 = { kh2sora_boss = boss }; cam(9000, "10")
	local on, asked = false, nil
	KH2Sora.XigbarView = function(t, last) asked = { t, last }; return on and { origin = Vector(1, 2, 3), angles = Angle(0, 33, 0), fov = 86, drawviewer = true } or nil end
	clock = 9000.5; check.eq(v().angles.r, -21, "his script's camera"); clock = 9000.6; v()
	check.eq(asked[1], 9000); check.eq(asked[2].roll, -21, "what the scope goes on from")
	on = true; check.eq(v().origin.x, 1); check.eq(KH2Sora.BossViewOn(), true); check.eq(KH2Sora.BossHoldAngles().y, 33)
	v(); check.eq(asked[2], nil, "once"); check.eq(KH2Sora.BossCamLast(), nil)
	on = false; check.eq(v(), nil, "no camera of the script after it: KH2's own, not the old one"); check.eq(KH2Sora.BossCamLast(), nil)
	on = true; v(); cam(9002, "20"); clock = 9002.5; on = false; check.eq(v().angles.r, -21, "the camera of the end")
	me.Alive = function() return false end; asked = nil; v(); check.eq(asked, nil, "down: nobody asks"); me.Alive = function() return true end
	me.nw2, boss.GetBossName, KH2Sora.GenLoad, KH2Sora.CameraOn, KH2Sora.XigbarView = {}, nil, gl, nil, was
end)

-- ---------------------------------------------------------------- his arrival and farewell on a fighter's screen (D-BOSS-604; made-up scenes, tests/lib/endcam.lua)
local E = require("kh2sora.core.bossending")
local told, going
local function ending(kind, t0, o)
	o = o or {}
	scene(t0, o)
	local make = require("lib.endcam")
	local gen = { motions = {}, start = require("lib.startcam")(), arrive = not o.none and make("arrive") or nil, leave = not o.none and make("leave") or nil }
	KH2Sora.GenLoad = { read = function(_, p) return p == "kh2sora/gen/boss_" .. boss.GetBossName() .. ".lua" and gen or nil end }
	local s = make(kind)
	me.nw2.kh2sora_intro = I.text(t0, s.len / 60, { 0, 0, 0 }, 0, kind == "arrive" and E.ARRIVE or E.LEAVE)
	if kind == "leave" then me.nw2.kh2sora_boss, me.nw2.kh2sora_scene = nil, boss end
	told, going = 0, nil
	_G.net.Start = function(n) check.eq(n, "kh2sora_boss_scene"); going = true end
	_G.net.WriteUInt, _G.net.SendToServer = function() end, function() check.eq(going, true); going, told = nil, told + 1 end
end
local function fade() return (KH2Sora.BossIntroFade()) or 0 end
local think = hooks["Think/kh2sora_bossending"]

check.run("the arrival: the room's camera round the place he stands on, black, no control, no HUD; then the start scene as ever", function()
	ending("arrive", 9100, { name = "comes" })
	local v, w = at(9100, 0.2); check.eq(w, 1); check.eq(fade() > 0.9, true); check.eq(KH2Sora.BossIntroHolds(), true); check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false)
	v = at(9100, 60); check.eq(fade(), 0)
	-- eye 100 to the left and 200 ahead of the mark (0, -300), 150 up
	check.near(v.pos[1], U.khcm_to_u(200), 1e-3); check.near(v.pos[2], U.khcm_to_u(100), 1e-3); check.near(v.pos[3], U.khcm_to_u(150), 1e-3)
	check.eq(KH2Sora.BossIntroOn(me), true); check.eq(KH2Sora.BossIntroWants(me), true)
	at(9100, 482); check.near(fade(), 0.5, 0.05); at(9100, 501); check.eq(fade(), 1); check.eq(KH2Sora.BossIntroHolds(), true); check.eq(told, 0)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9108.5, I.text(9108.5, 5, { 0, 0, 0 }, 0)
	v, w = at(9108.5, 0.5); check.eq(w, 1); check.near(v.pos[1], U.khcm_to_u(100), 1, "KH2's start scene"); check.eq(fade() > 0.9, true, "black over the change")
	at(9108.5, 60); check.eq(fade(), 0); at(9108.5, 301); check.eq(KH2Sora.BossIntroHolds(), false); check.eq(told, 0)
	gone()
end)

check.run("D-BOSS-607: its sound begins with the scene, once, and goes out with a press, with the scene and when it is broken off", function()
	local heard, ready = {}, true
	KH2Sora.BossSceneSound = function(ent, id) if not id then heard[#heard + 1] = "out" return end check.eq(ent, boss); if ready then heard[#heard + 1] = id end return ready end
	local function said(t) check.eq(table.concat(heard, " "), t); heard = {} end
	ending("arrive", 9120, { name = "sounds" }); at(9120, 0.2); at(9120, 1); at(9120, 60); said("7315041")
	keys = 1; at(9120, 61); said("out"); at(9120, 70); keys = 0; at(9120, 90); said("")
	ending("arrive", 9140, { name = "sounds2" }); ready = false; at(9140, 1); at(9140, 5); ready = true; at(9140, 6); at(9140, 7); at(9140, 501); said("7315041"); me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9148.5, I.text(9148.5, 5, { 0, 0, 0 }, 0); at(9148.5, 1); said("out")
	ending("arrive", 9150, { name = "sounds5" }); ready = false; at(9150, 1); ready = true; at(9150, 60); said("", "too late to fit the picture")
	ending("leave", 9160, { name = "sounds3" }); at(9160, 1); at(9160, 50); said("7315051"); me.nw2.kh2sora_introt = 0; at(9160, 51); at(9160, 52); said("out")
	ending("arrive", 9180, { name = "sounds4" }); cv.kh2sora_boss_intro = "0"; at(9180, 1); at(9180, 2); cv.kh2sora_boss_intro = "1"; said("")
	ending("arrive", 9190, { name = "sounds6" }); at(9190, 1); clock = 9191; think(); said("7315041"); me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9191.5, I.text(9191.5, 5, { 0, 0, 0 }, 0); think(); think(); said("out", "the scene is left while another view has the screen")
	KH2Sora.BossSceneSound = nil; gone()
end)

check.run("the arrival: the trail over the picture while the camera flies back, then none", function()
	local blur, hook_ = 0, hooks["RenderScreenspaceEffects/kh2sora_bossintro"]
	_G.DrawMotionBlur = function() blur = blur + 1 end
	ending("arrive", 9110, { name = "trails" }); at(9110, 1); at(9110, 300); hook_(); check.eq(blur, 0); at(9110, 380); hook_(); check.eq(blur, 1); at(9110, 450); hook_(); check.eq(blur, 1)
	gone()
end)

check.run("D-BOSS-604: the view between the scenes: what was pressed, the shot without room and the black stay in the scene they belong to", function()
	ending("arrive", 9500, { name = "between" }); at(9500, 1); at(9500, 60); KH2Sora.BossIntroPress(); at(9500, 61); at(9500, 62); check.eq(told, 1)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9502, I.text(9502, 5, { 0, 0, 0 }, 0)
	at(9502, 1); at(9502, 2); local v, w = at(9502, 60); check.eq(w, 1, "his press did not skip the start scene too"); check.eq(KH2Sora.BossIntroHolds(), true)
	ending("arrive", 9520, { name = "between" }); hullFrac = 0.2; v = at(9520, 60); check.near(v.pos[1], own.pos[1], 1e-9, "no room"); hullFrac = nil
	ending("leave", 9540, { name = "between" }); v = at(9540, 60); check.eq(math.abs(v.pos[1] - own.pos[1]) > 1, true, "the farewell has room")
	ending("arrive", 9560, { name = "between" }); at(9560, 1); at(9560, 501); check.eq(fade(), 1); clock = clock + 0.3; check.eq((KH2Sora.BossIntroFade()), nil, "another view has the screen: no black over it")
	ending("arrive", 9580, { name = "between2", none = true }); at(9580, 1); check.eq(KH2Sora.BossIntroWants(me), false, "a build from before: a Camera tool keeps the screen")
	ending("arrive", 9590, { name = "between" }); at(9590, 1); at(9590, 5); KH2Sora.BossIntroPress(); at(9590, 6); at(9590, 40); at(9590, 41); check.eq(told, 0, "too early to be meant for it: it does not wait for its moment")
	local loads = true; KH2Sora.ArenaLoads = function() return loads end
	ending("arrive", 9600, { name = "between" }); at(9600, 1); at(9600, 40); check.eq(fade(), 1, "black until the room is there"); loads = false; at(9600, 41); at(9600, 75); check.eq(fade(), 0)
	KH2Sora.ArenaLoads = nil; gone()
end)

check.run("the arrival: a press is said to the server once and the picture goes on; who sees none is not waited for", function()
	ending("arrive", 9200, { name = "comes2" }); at(9200, 1); at(9200, 60); keys = 1; at(9200, 61); at(9200, 62); check.eq(told, 1); check.eq(KH2Sora.BossIntroHolds(), true); keys = 0; at(9200, 70); check.eq(told, 1); check.eq(fade(), 0)
	ending("arrive", 9220, { name = "comes3" }); at(9220, 1); at(9220, 60); KH2Sora.BossIntroPress(); at(9220, 61); check.eq(told, 1, "the menu's and the pad's")
	ending("arrive", 9240, { name = "comes4" }); cv.kh2sora_boss_intro = "0"; local v, w = at(9240, 1); at(9240, 2); cv.kh2sora_boss_intro = "1"; check.eq(v, own); check.eq(told, 1); check.eq(KH2Sora.BossIntroHolds(), false)
	ending("arrive", 9260, { name = "comes5", none = true }); v = at(9260, 1); check.eq(v, own); check.eq(told, 1, "a build from before")
	ending("arrive", 9280, { name = "comes6" }); clock = 9280.2; think(); check.eq(told, 0); clock = 9280.7; think(); think(); check.eq(told, 1, "first person: nobody asks for the view")
	at(9280, 80); check.eq(KH2Sora.BossIntroHolds(), true, "he is back in the KH2 camera: he sees the rest")
	gone()
end)

check.run("the farewell: from under the white, a press ends it for him alone: dark, told, out of the dark; at its own end the same", function()
	ending("leave", 9300, { name = "goes" })
	local v, w = at(9300, -5); check.eq(v, own); check.eq(fade(), 0); v, w = at(9300, 0.5); check.eq(w, 1); check.eq(fade(), 0); check.eq(KH2Sora.BossIntroHolds(), true)
	at(9300, 80); keys = 1; at(9300, 81); at(9300, 87); check.eq(fade() > 0.3 and fade() < 0.7, true); at(9300, 94); check.eq(fade(), 1); check.eq(told, 1)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_scene = 0, nil; keys = 0
	v = at(9300, 96); check.eq(v, own); check.eq(KH2Sora.BossIntroHolds(), false); check.eq(KH2Sora.BossIntroOn(me), true, "still coming out of the dark"); check.eq(fade() > 0.9, true)
	at(9300, 111); check.near(fade(), 0.5, 0.1); at(9300, 130); check.eq(fade(), 0); check.eq(KH2Sora.BossIntroOn(me), false)
	ending("leave", 9320, { name = "goes" }); at(9320, 1); at(9320, 445); check.eq(fade(), 1); me.nw2.kh2sora_introt = 0; at(9320, 446); at(9320, 480); check.eq(fade(), 0); check.eq(told, 0)
	gone()
end)

check.run("Sora's own motion in it, for every player of it: his stand, then his guard; none before and after, none without the scene", function()
	ending("arrive", 9400, { name = "comes" })
	local function pose(g) clock = 9400 + g / 60 + (clock - KH2Sora.BossDrawnTime()); return KH2Sora.BossEndingPose(me) end
	check.eq(pose(-3), nil); local p = pose(50); check.eq(p.base, "gs_scene_stand"); check.near(p.frame, 50, 0.01); p = pose(250); check.eq(p.base, "gs_scene_guard"); check.near(p.frame, 20, 0.01)
	me.nw2.kh2sora_introt = 0; check.eq(pose(60), nil); scene(9420); clock = 9421; check.eq(KH2Sora.BossEndingPose(me), nil, "the start scene has its own")
	gone()
end)

check.run("D-BOSS-652: a shot that looks at a place under the floor (Saix's arrival, its last 1.5 s) is no shot without room", function()
	local real, from = util.TraceHull, nil
	util.TraceHull = function(t) from = t.start; local under = t.start.z - 4 < 0; return { StartSolid = under, Hit = under, Fraction = under and 0 or 1, HitPos = t.start } end
	local make = package.loaded["lib.endcam"]
	package.loaded["lib.endcam"] = function(k) local s = make(k); s.shots[1][3][5] = { { 0, 0, -19.45, 0, 0 } }; return s end
	ending("arrive", 9700, { name = "under" }); at(9700, 1); local v = at(9700, 60)
	check.near(v.pos[1], U.khcm_to_u(200), 1e-3, "KH2's place"); check.near(v.pos[3], U.khcm_to_u(150), 1e-3); check.eq(from.z >= 4, true)
	local dir = v.ang; check.eq(dir ~= nil, true)
	util.TraceHull, package.loaded["lib.endcam"] = real, make; gone()
end)

check.run("D-BOSS-653: the arrival waits in the black until this screen has the room; it says so once, also in first person and without the scene", function()
	local loads, said, think = true, 0, hooks["Think/kh2sora_bossarrive"]
	KH2Sora.ArenaLoads = function() return loads end
	ending("arrive", 9800, { name = "waits" })
	local start, send = _G.net.Start, _G.net.SendToServer
	_G.net.Start = function(n) check.eq(n, "kh2sora_boss_there") end; _G.net.SendToServer = function() said = said + 1 end
	local v, w = at(9800, -400); check.eq(w, 1, "no HUD over it"); check.eq(fade(), 1); check.eq(KH2Sora.BossIntroHolds(), true); check.eq(hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod"), false)
	clock = 9800 - 6; think(); check.eq(said, 0, "the room is still being made")
	loads = false; think(); think(); check.eq(said, 1); at(9800, -300); check.eq(fade(), 1)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9795, I.text(9795, 500 / 60, { 0, 0, 0 }, 0, E.ARRIVE)
	at(9795, 0.5); think(); check.eq(fade() > 0.9, true); at(9795, 32); check.eq(fade(), 0, "from its first picture on"); check.eq(said, 1)
	_G.net.Start, _G.net.SendToServer = start, send
	ending("arrive", 9900, { name = "waits2", none = true })
	_G.net.Start = function(n) check.eq(n, "kh2sora_boss_there") end; _G.net.SendToServer = function() said = said + 1 end
	loads = true; clock = 9895; think(); check.eq(said, 2, "a build from before waits for nothing")
	_G.net.Start, _G.net.SendToServer = start, send; KH2Sora.ArenaLoads = nil; gone()
end)

check.run("D-BOSS-655: the arrival and the farewell are shown larger than their camera says, both ways; the start scene is not", function()
	local function wide(k) return 2 * math.deg(math.atan(math.tan(math.rad(40) / 2) * 4 / 3 / k)) end
	ending("arrive", 9950, { name = "zoom" }); at(9950, 1); check.near(at(9950, 60).fov, wide(416 / 346), 1e-6)
	me.nw2.kh2sora_introt, me.nw2.kh2sora_intro = 9958.5, I.text(9958.5, 5, { 0, 0, 0 }, 0); at(9958.5, 1); check.near(at(9958.5, 60).fov, 2 * math.deg(math.atan(math.tan(math.rad(41.5) / 2) * 4 / 3)), 1e-6, "KH2's start scene")
	ending("leave", 9970, { name = "zoom" }); at(9970, 1); check.near(at(9970, 60).fov, wide(416 / 346), 1e-6)
	gone()
end)

-- D-BOSS-687. Filmed on a host with four copies on one PC: single pictures of the arrival and of the start scene took 0.3 to 0.6 s. The engine asks HUDShouldDraw and Think before it asks for the view
check.run("D-BOSS-687: one slow picture brings back neither HUD nor control nor the other players, and does not end the scene; another view does, as ever", function()
	local hud = function() return hooks["HUDShouldDraw/kh2sora_boss_intro"]("CHudGMod") end
	local other, isp = { IsPlayer = function() return true end }, me.IsPlayer
	me.IsPlayer = function() return true end
	local function slow(s) clock = clock + s; frameNo = frameNo + 1; think() end
	local function away(s) for _ = 1, math.floor(s * 60 + 0.5) do clock = clock + 1 / 60; frameNo = frameNo + 1; think() end end
	for i, s in ipairs({ 0.3, 0.7, 2 }) do
		local t0 = 10080 + 20 * i; ending("arrive", t0, { name = "saix" }); at(t0, 1); at(t0, 60); slow(s)
		check.eq(hud(), false, "arrival, a picture of " .. s .. " s"); check.eq(KH2Sora.BossIntroHolds(), true); check.eq(KH2Sora.BossStage(), true); check.eq(told, 0, "he still sees it")
		away(0.4); check.eq(hud(), nil, "another view"); check.eq(KH2Sora.BossIntroHolds(), false); check.eq(KH2Sora.BossStage(), false)
		away(0.4); check.eq(told, 1)
	end
	ending("leave", 10200, { name = "saix" }); at(10200, 1); at(10200, 60); slow(0.4); check.eq(hud(), false); check.eq(KH2Sora.BossAlone(other), true); away(0.4); check.eq(KH2Sora.BossAlone(other), false)
	for i, n in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do
		local t0 = 10280 + 20 * i; scene(t0, { name = n }); at(t0, 1); at(t0, 60); check.eq(hud(), false); local held = KH2Sora.BossIntroHolds(); if n == "saix" then check.eq(held, true) end slow(0.4); check.eq(hud(), false, n .. ": the start scene"); check.eq(KH2Sora.BossIntroHolds(), held); away(0.4); check.eq(hud(), nil)
	end
	scene(10700, { name = "roxas" }); at(10700, 1); at(10700, 60); slow(0.4); check.eq(hud(), nil, "the bosses published before: as they were")
	me.IsPlayer = isp; gone()
end)

check.run("D-BOSS-656: in the farewell this screen shows its own player alone; skipped, over, or not in it: everybody", function()
	local other, prop = { IsPlayer = function() return true end }, { IsPlayer = function() return false end }
	local hide, isp = hooks["PrePlayerDraw/kh2sora_boss_alone"], me.IsPlayer
	me.IsPlayer = function() return true end
	local function alone() check.eq(KH2Sora.BossAlone(me), false); check.eq(KH2Sora.BossAlone(prop), false); check.eq(KH2Sora.BossAlone(nil), false); check.eq(hide(other), KH2Sora.BossAlone(other) or nil); return KH2Sora.BossAlone(other) end
	clock = clock + 1; check.eq(alone(), false)
	ending("arrive", 10000, { name = "row" }); at(10000, 1); at(10000, 60); check.eq(alone(), false, "the arrival is not one of them")
	ending("leave", 10020, { name = "row" }); at(10020, 1); check.eq(alone(), true); at(10020, 60); check.eq(alone(), true)
	keys = 1; at(10020, 61); at(10020, 94); me.nw2.kh2sora_introt, me.nw2.kh2sora_scene = 0, nil; keys = 0; at(10020, 96); check.eq(alone(), false, "he skipped it: the others are back at once")
	ending("leave", 10040, { name = "row" }); at(10040, 1); check.eq(alone(), true); clock = clock + 0.3; check.eq(alone(), false, "another view has the screen")
	at(10040, 60); check.eq(alone(), true); local alive = me.Alive; me.Alive = function() return false end; check.eq(alone(), false, "beaten: he sees all of them"); me.Alive = alive
	me.IsPlayer = isp; gone()
end)
