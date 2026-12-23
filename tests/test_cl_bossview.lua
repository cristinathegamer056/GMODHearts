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
me.GetNW2Float, me.GetNW2String, me.GetNW2Entity = me.GetNW2Int, me.GetNW2Int, me.GetNW2Int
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
	me.nw2, boss.GetBossName, KH2Sora.GenLoad, KH2Sora.CameraOn = {}, nil, nil, nil
end)

check.run("review I4: the white is on the boss's drawn time, as the two it hides", function()
	local a
	_G.surface = { SetDrawColor = function(_, _, _, x) a = x end, DrawRect = function() end }
	_G.ScrW, _G.ScrH = function() return 1 end, function() return 1 end
	me.nw2 = { kh2sora_capwo = 20, kh2sora_capwon = 1, kh2sora_capwi = 0, kh2sora_capwin = 0 }
	ct = 20.02
	check.eq(KH2Sora.BossDrawnTime() < 20, true); hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, nil, "the whiteout's frame is not drawn yet")
	ct = 20.02 + (ct - KH2Sora.BossDrawnTime()); hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, 255)
	me.nw2 = { kh2sora_capwi = 30, kh2sora_capwin = 8 } -- the take-back's: a whitein alone
	a, ct = nil, 29; hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, nil)
	ct = 30.2; hooks["HUDPaint/kh2sora_boss_hold_white"](); check.eq(a, 255)
	me.nw2 = {}
end)

-- D-BOSS-32: the fight's intro camera (core/bossintro.lua), mixed into the KH2 camera's own view (cl_camera.lua)
local clock, cursor, keys = 0, false, 0
_G.CurTime = function() return clock end
_G.vgui = { CursorVisible = function() return cursor end }
local gameui, frameNo, startSolid = false, 0, false
_G.FrameNumber = function() return frameNo end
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
