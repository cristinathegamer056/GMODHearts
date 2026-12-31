-- cl_camera.lua's CalcView hook under small GMod stubs: the KH2 camera's view, and the boss fight's intro shot over it
-- (D-BOSS-32: KH2Sora.BossIntroOn / BossIntroView, cl_boss.lua; here a stand-in for them).
local check = require("lib.check")
local hooks, frame = {}, 0
local V = {}
V.__index = V
local function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function V:LengthSqr() return self.x ^ 2 + self.y ^ 2 + self.z ^ 2 end
function V:Length2DSqr() return self.x ^ 2 + self.y ^ 2 end
function V:Distance(b) return math.sqrt((self - b):LengthSqr()) end
function V:Angle() return { p = math.deg(math.atan2(-self.z, math.sqrt(self:Length2DSqr()))), y = math.deg(math.atan2(self.y, self.x)), r = 0 } end
_G.Vector, _G.Angle = Vector, function(p, y, r) return { p = p, y = y, r = r } end
_G.LerpVector = function(t, a, b) return a + (b - a) * t end
_G.Lerp = function(t, a, b) return a + (b - a) * t end
local cvs = { kh2sora_feature_camera = "1", kh2sora_debug_cam_blend_slow = "1" }
local function cv(n)
	return { GetBool = function() return (tonumber(cvs[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cvs[n]) or 0 end }
end
_G.GetConVar, _G.CreateClientConVar, _G.GetConVarNumber = cv, cv, function() return 0 end
_G.CLIENT, _G.NULL, _G.MASK_SOLID = true, nil, 3
_G.IN_FORWARD, _G.IN_BACK, _G.IN_MOVERIGHT, _G.IN_MOVELEFT = 8, 16, 1024, 512
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.FrameNumber, _G.FrameTime = function() return frame end, function() return 1 / 60 end
_G.RealTime, _G.CurTime = function() return 0 end, function() return 0 end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.util = { TraceHull = function() return { Hit = false } end, TraceLine = function() return { Hit = false } end }
_G.table.Copy = _G.table.Copy or function(t) local c = {}; for k, v in pairs(t) do c[k] = v end return c end
local me = { alive = true, vehicle = false }
function me:Alive() return self.alive end
function me:InVehicle() return self.vehicle end
function me:EyeAngles() return Angle(0, 0, 0) end
me.pos = Vector(0, 0, 0)
function me:GetPos() return self.pos end
function me:GetVelocity() return Vector(0, 0, 0) end
function me:GetNW2Int(_, d) return d end
me.GetNW2Float = me.GetNW2Int
function me:KeyDown() return false end
function me:GetObserverMode() return self.observer or 0 end
function me:GetViewEntity() return self.through or self end
_G.OBS_MODE_NONE = 0
_G.LocalPlayer = function() return me end
_G.KH2Sora = { Log = function() end, IsSora = function() return true end }
dofile("addon/kh2sora/lua/kh2sora/cl_camera.lua")
local function view()
	frame = frame + 1
	return hooks["CalcView/kh2sora_camera"](me, Vector(0, 0, 64), Angle(0, 0, 0), 90)
end

check.run("the camera goes through a boss, a prop stops it", function()
	local got, line, hull = {}, _G.util.TraceLine, _G.util.TraceHull
	_G.util.TraceHull = function(t) got[#got + 1] = t.filter return hull(t) end
	_G.util.TraceLine = function(t) got[#got + 1] = t.filter return line(t) end
	for _ = 1, 3 do view() end
	_G.util.TraceLine, _G.util.TraceHull = line, hull
	local no = function() return false end
	local prop, b = { IsPlayer = no, IsNPC = no, IsNextBot = no }, require("lib.boss_stub").new(Vector, { pos = Vector(0, 0, 0) })
	check.eq(#got > 0, true)
	for _, f in ipairs(got) do check.eq(f(b), false); check.eq(f(prop), true) end
end)

check.run("its traces ask the engine for no new tables (speed, 2026-12-22): the same requests and one result, used again", function()
	local line, hull = _G.util.TraceLine, _G.util.TraceHull
	local wall, reqs, outs, n = true, {}, {}, 0
	local function trace(t) -- as GMod: the result goes into t.output; the hull starts in a wall every second time: then the line is asked
		n = n + 1
		reqs[t], outs[t.output or {}] = true, true
		local o = t.output or {}
		o.StartSolid, o.Hit = t.mins ~= nil and n % 4 < 2, wall
		o.HitPos, o.HitNormal = t.start + (t.endpos - t.start) * 0.5, Vector(0, 0, 1)
		if not t.output then return o end
	end
	_G.util.TraceLine, _G.util.TraceHull = trace, trace
	for _ = 1, 40 do view() end
	_G.util.TraceLine, _G.util.TraceHull = line, hull
	local function count(t) local k = 0 for _ in pairs(t) do k = k + 1 end return k end
	check.eq(n > 60, true, n .. " traces"); check.eq(count(outs), 1, "results"); check.eq(count(reqs) <= 6, true, "requests: " .. count(reqs))
	for _ = 1, 60 do view() end
end)

-- gm_construct's red wall (live 2026-12-22, four players: a dark slab over the picture): x 1024 to 1040, with a window hole 168 wide and 32 high.
-- The lock camera is low (Roxas hangs in the air), so it went into the hole, under its lintel, and out again as Sora moved
local function box(x0, y0, z0, x1, y1, z1) return { { 1, 0, 0, x1 }, { -1, 0, 0, -x0 }, { 0, 1, 0, y1 }, { 0, -1, 0, -y0 }, { 0, 0, 1, z1 }, { 0, 0, -1, -z0 } } end
local function boxTrace(world) -- the engine's: a box against boxes, 1/32 off their faces
	return function(t)
		local a, b, m = t.start, t.endpos, t.maxs or Vector(0, 0, 0)
		local best, bn, solid = 1, nil, false
		for _, br in ipairs(world) do
			local from, to, n, out, miss = -1, 1, nil, false, false
			for _, p in ipairs(br) do
				local d = p[4] + m.x * math.abs(p[1]) + m.y * math.abs(p[2]) + m.z * math.abs(p[3])
				local d1, d2 = a.x * p[1] + a.y * p[2] + a.z * p[3] - d, b.x * p[1] + b.y * p[2] + b.z * p[3] - d
				if d1 > 0 then out = true end
				if d1 > 0 and d2 >= d1 then miss = true break end
				if d1 > d2 and d1 > 0 then
					local f = math.max(0, (d1 - 1 / 32) / (d1 - d2))
					if f > from then from, n = f, p end
				elseif d2 > d1 and d2 > 0 then
					to = math.min(to, -d1 / (d2 - d1))
				end
			end
			if not miss and not out then solid, best = true, 0 end
			if not miss and out and n and from < to and from < best then best, bn = from, n end
		end
		local o = t.output or {}
		o.StartSolid, o.Hit, o.Fraction = solid, best < 1, best
		o.HitPos = a + (b - a) * best
		o.HitNormal = bn and Vector(bn[1], bn[2], bn[3]) or Vector(0, 0, 0)
		if not t.output then return o end
	end
end
local FLOOR = box(0, -2000, -160, 3000, 2000, -144)
local function inWorld(world, lock, fn)
	local line, hull = _G.util.TraceLine, _G.util.TraceHull
	_G.util.TraceLine, _G.util.TraceHull = boxTrace(world), boxTrace(world)
	KH2Sora.BossIntroOn, KH2Sora.DrawYaw = nil, function() return 180 end
	local eyes = me.EyeAngles
	me.EyeAngles = function() return Angle(0, 180, 0) end -- he looks away from the wall
	me.alive = false; view(); me.alive = true
	if lock then
		cvs.kh2sora_feature_lockon = "1"
		local boss = {}
		me.GetLockTarget = function() return boss end
		V.ToScreen = function() return { x = 0, y = 0 } end
		KH2Sora.BossCenter = function() return Vector(560, -150, -60) end
		KH2Sora.HasKeyblade = function() return true end
		_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
		_G.input, _G.MOUSE_RIGHT = { IsMouseDown = function() return false end }, 108
	end
	local ok, err = pcall(fn)
	me.EyeAngles = eyes
	_G.util.TraceLine, _G.util.TraceHull = line, hull
	cvs.kh2sora_feature_lockon, me.GetLockTarget, KH2Sora.BossCenter, KH2Sora.DrawYaw = nil, nil, nil, nil
	me.pos = Vector(0, 0, 0); me.alive = false; view(); me.alive = true
	if not ok then error(err, 0) end
end
local function wallWith(y0, y1, z0, z1) -- a wall with one hole
	return { FLOOR, box(1024, -2000, -144, 1040, y0, 200), box(1024, y1, -144, 1040, 2000, 200), box(1024, y0, -144, 1040, y1, z0), box(1024, y0, z1, 1040, y1, 200) }
end
local function furthest(x, from, to, step)
	local most, jump, last = -1e9, 0, nil
	for _ = 1, 200 do me.pos = Vector(x, from, -144); view() end
	for y = from, to, step do
		me.pos = Vector(x, y, -144)
		local e = view().origin
		if last then jump = math.max(jump, math.abs(e.x - last)) end
		most, last = math.max(most, e.x), e.x
	end
	return most, jump
end

check.run("a hole too narrow for Sora is a wall for the camera (live 2026-12-22)", function()
	for _, x in ipairs({ 895, 960, 1008 }) do -- (1008: he stands against the wall)
		inWorld(wallWith(-428, -260, -100, -68), true, function() -- the window: 32 high
			local most, jump = furthest(x, -600, -100, 3)
			check.eq(most < 1024, true, ("x %d: the eye stays outside: %.1f"):format(x, most))
			check.eq(jump < 3, true, ("x %d: no jump at the hole's ends: %.1f"):format(x, jump))
		end)
	end
	local splayed = wallWith(-432, -256, -104, -64) -- as it is on the map: 40 high at the wall's face, 32 inside
	local s = math.sqrt(0.5)
	splayed[#splayed + 1] = box(1024, -432, -68, 1040, -256, -64); splayed[#splayed][7] = { -s, 0, -s, (-1024 + 64) * s }
	splayed[#splayed + 1] = box(1024, -432, -104, 1040, -256, -100); splayed[#splayed][7] = { -s, 0, s, (-1024 - 104) * s }
	splayed[#splayed + 1] = box(1024, -432, -104, 1040, -428, -64); splayed[#splayed][7] = { -s, s, 0, (-1024 - 432) * s } -- its side
	inWorld(splayed, true, function() -- slanting along the wall past the window's side: the eye stays at the wall
		me.EyeAngles = function() return Angle(0, 160, 0) end
		me.alive = false; view(); me.alive = true
		local _, jump = furthest(895, -303, -303, 1)
		local last
		for i = 1, 120 do
			me.pos = Vector(895, -303 - i * 3, -144)
			local e = view().origin
			if last then jump = math.max(jump, math.abs(e.x - last)) end
			last = e.x
		end
		check.eq(jump < 5, true, ("past its side: %.1f"):format(jump))
	end)
	for _, x in ipairs({ 895, 1008 }) do inWorld(splayed, true, function()
		local most, jump = furthest(x, -600, -100, 3)
		check.eq(most < 1024.5, true, ("splayed, x %d: %.1f"):format(x, most)); check.eq(jump < 3, true, ("splayed, x %d: no jump: %.1f"):format(x, jump))
	end) end
	inWorld(wallWith(-350, -326, -144, 0), true, function() -- a slit, 24 wide
		check.eq(furthest(895, -600, -100, 3) < 1024, true, "a slit")
	end)
end)

check.run("a door, a rail and a low wall stop the camera no more than before", function()
	inWorld(wallWith(-380, -300, -144, -20), true, function()
		check.eq(furthest(1000, -345, -335, 0.1) > 1040, true, "it goes through a door 80 wide")
	end)
	inWorld({ FLOOR, box(1024, -2000, -144, 1040, 2000, -104) }, true, function() -- a wall 40 high, open above
		check.eq(furthest(960, -400, -300, 3) > 1040, true, "over a low wall")
	end)
	inWorld({ FLOOR, box(1024, -2000, -60, 1040, 2000, 0) }, true, function()
		check.eq(furthest(960, -400, -300, 3) > 1040, true, "under a beam")
	end)
end)

-- Twilight Town (Task 10): KH2's own walls for the camera (sh_town.lua TownWalls / TownRay), here made-up ones; its body ground is an entity
local Town = require("kh2sora.core.town")
local MARGIN = 5 / 2.54 -- u: KH2's 5 cm off the face
local function camWall(x, y0, y1, z0, z1, flag) return { flag or 0x3F0, x, y1, z0, x, y0, z0, x, y0, z1, x, y1, z1 } end -- open to -x, where he stands
local function inTown(faces, things, fn)
	local soup = Town.grid(Town.soup({ camera = faces }, "camera"), 256)
	KH2Sora.TownWalls = function(set) return set == "camera" or nil end
	KH2Sora.TownRay = function(set, a, b) check.eq(set, "camera") return Town.ray(soup, a.x, a.y, a.z, b.x - a.x, b.y - a.y, b.z - a.z, true) end
	local ok, err = pcall(inWorld, things, false, fn)
	KH2Sora.TownWalls, KH2Sora.TownRay = nil, nil
	if not ok then error(err, 0) end
end
local function rest(x, y, z) -- where the eye comes to rest behind him (he looks to -x)
	me.pos = Vector(x, y or 0, z or -144)
	me.alive = false; view(); me.alive = true
	local v
	for _ = 1, 200 do v = view() end
	return v.origin
end

check.run("Twilight Town: the camera ends 5 cm before KH2's own wall, asked as KH2 asks: a line, from the open side only", function()
	local free
	inTown({}, { FLOOR }, function() free = rest(900) end)
	check.eq(free.x > 1050, true, "nothing in the way: " .. free.x)
	inTown({ camWall(1000, -500, 500, -144, 300) }, { FLOOR }, function()
		check.near(rest(900).x, 1000 - MARGIN, 0.1, "before the wall")
		check.near(rest(990).x, 1000 - MARGIN, 0.1, "his back near it")
		check.near(rest(1010).x, free.x + 110, 0.5, "behind that wall: it does not hold it")
	end)
	inTown({ camWall(1000, -500, -10, -144, 300), camWall(1000, 10, 500, -144, 300) }, { FLOOR }, function()
		check.near(rest(900).x, free.x, 0.5, "KH2's walls have no holes by mistake: a gap of 20 u is one")
	end)
end)

check.run("Twilight Town: a player without this ground: neither KH2's walls nor the ground hold his camera, things do", function()
	local free
	inTown({}, { FLOOR }, function() free = rest(900) end)
	KH2Sora.TownPlain = function(p) return p == me and me.kh2sora_townplain == true end
	KH2Sora.IsTownGround = function(e) return e.town == true end
	me.kh2sora_townplain = true
	local ok, err = pcall(function()
		inTown({ camWall(1000, -500, 500, -144, 300) }, { FLOOR }, function() check.near(rest(900).x, free.x, 0.5, "through the wall") end)
		inTown({ camWall(1000, -500, 500, -144, 300) }, { FLOOR, box(960, -200, -144, 980, 200, 100) }, function() check.near(rest(900).x, 960 - 4 - MARGIN, 0.5, "a thing") end)
		local no = function() return false end
		local ground, got = { town = true, IsPlayer = no, IsNPC = no, IsNextBot = no, GetClass = function() return "kh2sora_town" end }, {}
		local line, hull = _G.util.TraceLine, _G.util.TraceHull
		_G.util.TraceHull = function(t) got[#got + 1] = t.filter(ground) return hull(t) end
		_G.util.TraceLine = function(t) got[#got + 1] = t.filter(ground) return line(t) end
		for _ = 1, 3 do view() end
		_G.util.TraceLine, _G.util.TraceHull = line, hull
		check.eq(#got > 0, true) for _, v in ipairs(got) do check.eq(v, false, "the ground, also in a build without walls") end
	end)
	me.kh2sora_townplain, KH2Sora.TownPlain, KH2Sora.IsTownGround = nil, nil, nil
	if not ok then error(err, 0) end
end)

check.run("Twilight Town: a flat face of kind 5 over the square holds only the eye's height (EXE)", function()
	local lid = { 0x5, 0, -500, -50, 0, 500, -50, 2000, 500, -50, 2000, -500, -50 } -- open to below
	local low, high
	inTown({}, { FLOOR }, function() high = rest(900) end)
	check.eq(high.z > -50, true, "the eye would be over it: " .. high.z)
	inTown({ lid }, { FLOOR }, function() low = rest(900) end)
	check.near(low.z, -50 - MARGIN, 0.1, "5 cm under it") check.near(low.x, high.x, 1.5, "as far off as before")
	lid[1] = 0x3F0
	inTown({ lid }, { FLOOR }, function() low = rest(900) end)
	check.eq(low.x < high.x - 20, true, "any other kind draws it in: " .. low.x)
end)

check.run("Twilight Town: things stop the camera as on every map, the nearer counts; the body's ground does not", function()
	local thing = box(960, -200, -144, 980, 200, 100)
	inTown({ camWall(1000, -500, 500, -144, 300) }, { FLOOR, thing }, function() check.near(rest(900).x, 960 - 4 - MARGIN, 0.5, "the thing before the wall") end)
	inTown({ camWall(940, -500, 500, -144, 300) }, { FLOOR, thing }, function() check.near(rest(900).x, 940 - MARGIN, 0.1, "the wall before the thing") end)
	local no = function() return false end
	local ground = { IsPlayer = no, IsNPC = no, IsNextBot = no, GetClass = function() return "kh2sora_town" end }
	KH2Sora.IsTownGround = function(e) return e == ground end
	local got = {}
	local function look()
		local line, hull = _G.util.TraceLine, _G.util.TraceHull
		_G.util.TraceHull = function(t) got[#got + 1] = t.filter(ground) return hull(t) end
		_G.util.TraceLine = function(t) got[#got + 1] = t.filter(ground) return line(t) end
		for _ = 1, 3 do view() end
		_G.util.TraceLine, _G.util.TraceHull = line, hull
	end
	inTown({}, { FLOOR }, look)
	check.eq(#got > 0, true) for _, v in ipairs(got) do check.eq(v, false, "with walls of its own") end
	got = {} look()
	check.eq(#got > 0, true) for _, v in ipairs(got) do check.eq(v, true, "a build without them: the ground stops it") end
	KH2Sora.IsTownGround = nil
end)

check.run("without the boss files: the KH2 camera's own view", function()
	local v = view()
	check.eq(v ~= nil and v.drawviewer, true)
end)

check.run("CameraOn: the KH2 camera is this player's view (cl_boss.lua: his event camera runs on after a hold only then)", function()
	check.eq(KH2Sora.CameraOn(me), true)
	cvs.kh2sora_feature_camera = "0"; check.eq(KH2Sora.CameraOn(me), false, "off = first person"); cvs.kh2sora_feature_camera = "1"
	me.alive = false; check.eq(KH2Sora.CameraOn(me), false); me.alive = true
end)

check.run("in deep water his view angles are level (the KH2 camera looks down on him: swimming on would take him under), on a ladder and on land the camera's", function()
	for _ = 1, 30 do view() end
	for _, way in ipairs({ "water", "ladder", "dry", "none" }) do
		KH2Sora.EngineWay = function() return way ~= "none" and way or nil end
		local got = {}
		local cmd = { SetViewAngles = function(_, a) got[#got + 1] = a.p end }
		local p = view().angles.p
		hooks["InputMouseApply/kh2sora_camera"](cmd, 0, 0); hooks["CreateMove/kh2sora_camera"](cmd)
		check.eq(#got, 2); check.eq(p > 3, true, "it looks down: " .. p)
		for _, a in ipairs(got) do check.eq(a, way == "water" and 0 or p, way) end
	end
	KH2Sora.EngineWay = nil
end)

-- mistake hunt, in 1.3.0: the Camera tool's key, a prop's "Drive", an admin's spectating did nothing on the picture
check.run("somebody else has given him a view (Camera tool, a map's camera, Drive, spectating): all of ours steps aside, and comes back behind him", function()
	local function hands() -- what this file takes: the picture, his own body in it, the mouse, the view angles, the crosshair
		local set = 0
		local cmd = { SetViewAngles = function() set = set + 1 end }
		local v = view()
		local mouse = hooks["InputMouseApply/kh2sora_camera"](cmd, 5, 5)
		hooks["CreateMove/kh2sora_camera"](cmd)
		return v ~= nil, hooks["ShouldDrawLocalPlayer/kh2sora_camera"](me) == true, mouse == true, set, hooks["HUDShouldDraw/kh2sora_camera"]("CHudCrosshair") == false, KH2Sora.CameraActive()
	end
	local function are(on, what)
		local v, body, mouse, set, cross, active = hands()
		check.eq(v, on, what .. ": picture"); check.eq(body, on, what .. ": body"); check.eq(mouse, on, what .. ": mouse"); check.eq(set, on and 2 or 0, what .. ": angles")
		check.eq(cross, on, what .. ": crosshair"); check.eq(active, on, what)
	end
	are(true, "his own")
	for _, how in ipairs({ "through", "observer" }) do
		me[how] = how == "through" and {} or 5
		for _ = 1, 3 do are(false, how) end
		check.eq(KH2Sora.CameraOn(me), true, "a boss's scenes ask this: they keep their right")
		me[how] = nil
		are(true, "back from " .. how); check.eq(view().origin.x < -50, true, "behind him")
	end
	for _, scene in ipairs({ "BossHold", "BossWatch", "BossIntroWants" }) do
		local was = KH2Sora[scene]
		me.through = {}
		KH2Sora[scene] = function() return scene == "BossWatch" and Vector(500, 0, 50) or true end

		check.eq(view() ~= nil, true, scene .. ": a boss's scene has the picture")
		KH2Sora[scene], me.through = was, nil
	end
	KH2Sora.BossIntroOn, KH2Sora.BossIntroWants, me.through = function() return true end, function() return false end, {}
	are(false, "the fight itself, after its start scene")
	KH2Sora.BossIntroOn, KH2Sora.BossIntroWants, me.through = nil, nil, nil
	view()
end)

check.run("a gun's shoulder camera steps aside too, at once and with no turn of his view", function()
	local on, turned, eye, draw = true, 0, KH2Sora.ShoulderEye, KH2Sora.ShoulderCamOn
	KH2Sora.ShoulderCamOn, KH2Sora.ShoulderEye = function() return on end, function() return Vector(-30, 10, 60) end
	KH2Sora.ShoulderAim, me.SetEyeAngles = function() end, function() turned = turned + 1 end
	for _ = 1, 40 do view() end
	check.eq(KH2Sora.ShoulderW(), 1); turned = 0
	me.through = {}
	check.eq(view(), nil); check.eq(KH2Sora.ShoulderW(), 0); check.eq(hooks["ShouldDrawLocalPlayer/kh2sora_camera"](me), nil)
	check.eq(hooks["HUDShouldDraw/kh2sora_camera"]("CHudCrosshair"), nil); check.eq(turned, 0)
	me.through = nil
	for _ = 1, 40 do view() end
	check.eq(KH2Sora.ShoulderW(), 1)
	on = false
	for _ = 1, 40 do view() end
	KH2Sora.ShoulderCamOn, KH2Sora.ShoulderEye, me.SetEyeAngles = draw, eye, nil
end)

check.run("D-BOSS-32: the hook hands its finished view to the intro and shows what comes back", function()
	local on, w, asked = true, 1, 0
	KH2Sora.BossIntroOn = function(p) return p == me and on end
	KH2Sora.BossIntroView = function(p, base)
		asked = asked + 1
		check.eq(p, me); check.eq(#base.pos, 3); check.eq(#base.ang, 3); check.eq(base.fov > 10, true, "degrees")
		return { pos = { 1, 2, 3 }, ang = { 4, 5, 6 }, fov = 60 }, w
	end
	local v = view()
	check.eq(asked, 1)
	check.eq(v.origin.x, 1); check.eq(v.origin.z, 3); check.eq(v.angles.y, 5); check.eq(v.fov, 60); check.eq(v.drawviewer, true)
	w = 0
	v = view()
	check.eq(asked, 2); check.eq(v.fov ~= 60, true, "weight 0: his own view")
	on = false
	view(); check.eq(asked, 2, "M2: no start time: not asked")
	on, w = true, 1
	me.alive = false; view(); me.alive = true
	me.vehicle = true; view(); me.vehicle = false
	KH2Sora.BossViewOn = function() return true end; check.eq(view(), nil); KH2Sora.BossViewOn = nil
	check.eq(asked, 2, "dead, in a vehicle, a boss view: not asked")
end)

-- after a clash (live 2026-12-21 r4: about 2 s without Sora in the picture). KH2: when the event's camera ends the field camera starts anew
-- behind the player, there at once (EXE), at its normal distance (EXE: +0x58 = +0xCC), not the one it had
check.run("the KH2 camera after a boss's hold: behind Sora where he stands now, in the first frame", function()
	KH2Sora.BossIntroOn = nil
	for _, yaw in ipairs({ 90, -135 }) do
		me.pos = Vector(0, 0, 0)
		for _ = 1, 120 do view() end
		local dist = 420 / 2.54
		local held = true
		KH2Sora.BossViewOn = function() return held end
		KH2Sora.BossHoldView = function() return held end
		KH2Sora.DrawYaw = function() return yaw end
		me.pos = Vector(700, -400, 0)
		for _ = 1, 200 do
			check.eq(view(), nil, "the hold's own view")
			hooks["InputMouseApply/kh2sora_camera"]({ SetViewAngles = function() end }, 40, 0, nil) -- (the mouse moves meanwhile)
		end
		held = false
		local f = { x = math.cos(math.rad(yaw)), y = math.sin(math.rad(yaw)) }
		for i = 1, 30 do
			local v = view()
			local dx, dy = me.pos.x - v.origin.x, me.pos.y - v.origin.y
			local d = math.sqrt(dx * dx + dy * dy)
			check.eq((dx * f.x + dy * f.y) / d > 0.99, true, "frame " .. i .. ": behind him")
			check.near(d, dist, 0.5, "frame " .. i .. ": KH2's own distance")
			check.eq(math.abs(((v.angles.y - yaw + 180) % 360) - 180) < 5, true, "frame " .. i .. ": looks at him")
		end
		KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = nil, nil, nil
	end
end)

check.run("a wall close behind Sora when it starts anew: never behind that wall, from the first frame on", function()
	local WALL = -60 -- solid from x -60 on (u); Sora at 0 looks along +x
	local function trace(t)
		if t.start.x <= WALL then return { Hit = true, StartSolid = true, HitPos = t.start, HitNormal = Vector(0, 0, 0) } end
		if t.endpos.x >= WALL then return { Hit = false } end
		local f = (WALL - t.start.x) / (t.endpos.x - t.start.x)
		return { Hit = true, HitPos = t.start + (t.endpos - t.start) * f, HitNormal = Vector(1, 0, 0) }
	end
	local line, hull = _G.util.TraceLine, _G.util.TraceHull
	me.pos = Vector(900, 0, 0)
	for _ = 1, 60 do view() end
	_G.util.TraceLine, _G.util.TraceHull = trace, trace
	KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = function() return true end, function() return true end, function() return 0 end
	me.pos = Vector(0, 0, 0)
	view()
	KH2Sora.BossViewOn, KH2Sora.BossHoldView = nil, nil
	for i = 1, 60 do
		local v = view()
		check.eq(v.origin.x > WALL, true, "frame " .. i .. ": " .. v.origin.x)
		check.eq(v.origin.x < -10, true, "frame " .. i .. ": still behind him")
	end
	_G.util.TraceLine, _G.util.TraceHull, KH2Sora.DrawYaw = line, hull, nil
end)

check.run("his camera ends with an ease (EXE with 1): from its last picture over to behind Sora, no jump", function()
	KH2Sora.DrawYaw = function() return 0 end
	me.pos = Vector(0, 0, 0)
	for _ = 1, 60 do view() end
	local on = true
	KH2Sora.BossViewOn, KH2Sora.BossHoldView = function() return on end, function() return on end
	KH2Sora.BossHoldAngles = function() return Angle(10, 77, 0) end
	view()
	local cmd; hooks["CreateMove/kh2sora_camera"]({ SetViewAngles = function(_, a) cmd = a end })
	check.eq(cmd.y, 77, "the stick goes by the picture that is shown (EXE reads the live camera)")
	on = false
	KH2Sora.BossCamLast = function() KH2Sora.BossCamLast = nil; return { ease = true, eye = Vector(-60, 200, 90), look = Vector(0, 0, 45), roll = -21, fov = 53.65 } end
	local before = { origin = Vector(-60, 200, 90), angles = { r = -21 }, fov = 53.65 }
	for i = 1, 240 do
		local v = view()
		check.eq(v.origin:Distance(before.origin) < 40, true, "frame " .. i .. ": a step of " .. v.origin:Distance(before.origin))
		check.eq(math.abs(v.angles.r - before.angles.r) < 6, true, "roll"); check.eq(math.abs(v.fov - before.fov) < 8, true, "width")
		if i == 1 then check.eq(v.angles.r < -10, true, "starts with its roll") end
		before = v
	end
	check.eq(math.abs(before.origin.y) < 2 and before.origin.x < -100, true, "behind him"); check.near(before.angles.r, 0, 0.1); check.near(before.fov, math.deg(1.5), 0.1)
	KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.BossHoldAngles, KH2Sora.DrawYaw = nil, nil, nil, nil
end)

-- live 2026-12-22: a lock-on half a second before the clash left the camera at 462 cm, or at 276 cm looking 28 degrees up, until Sora moved
check.run("whatever the lock-on camera was doing before the hold: 420 cm and about 11 degrees down after it, and it stays there", function()
	local target = { GetPos = function() return Vector(100, 0, 0) end, OBBCenter = function() return Vector(0, 0, 36) end, LocalToWorld = function() local v = Vector(100, 0, 36); v.ToScreen = function() return { x = 0, y = 0 } end; return v end }
	KH2Sora.HasKeyblade = function() return false end
	KH2Sora.DrawYaw = function() return 0 end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	cvs.kh2sora_feature_lockon = "1"
	local zoom = 0
	KH2Sora.Pad = { BTN = { R3 = 1 }, Read = function() return { lx = 0, ly = 0, rx = 0, ry = zoom, r2 = 0, buttons = 0 } end }
	for _, c in ipairs({ { 1, 60 }, { -1, 60 }, { 1, 5 }, { 0, 30 } }) do
		me.pos = Vector(0, 0, 0)
		zoom = c[1]; for _ = 1, c[2] do view() end
		me.GetLockTarget = function() return target end
		zoom = 0; for _ = 1, 30 do view() end -- 0.5 s of lock-on
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = function() return true end, function() return true end
		view(); me.GetLockTarget = nil; view()
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = nil, nil
		for i = 1, 120 do
			local v = view()
			check.near(math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2) * 2.54, 420, 1, "zoom " .. c[1] .. " frame " .. i)
			check.near(v.angles.p, math.deg(math.atan2(81.2, 420)), 0.5)
		end
	end
	KH2Sora.HasKeyblade, KH2Sora.DrawYaw, KH2Sora.Pad, cvs.kh2sora_feature_lockon = nil, nil, nil, nil
end)

-- user, 2026-12-28: "when you dodge roll and continue pushing the left stick forward, the camera moves a little bit". The roll's motion creeps back
-- at its end (DATA A180: 438.4 cm at GFR 24, 437.4 at 34); by the way he moves he then faced the camera, and it began to go round him (3.3 deg)
check.run("the turn behind him goes by where he faces, not by the way he moves (EXE reads his direction, +0x60)", function()
	local at, vel, auto = me.pos, me.GetVelocity, cvs.kh2sora_camera_auto
	cvs.kh2sora_camera_auto = "1"
	KH2Sora.Pad = { BTN = { R3 = 1 }, Read = function() return { lx = 0, ly = 1, rx = 0, ry = 0, r2 = 0, buttons = 0 } end }
	local face = 0
	KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = function() return true end, function() return true end, function() return 0 end
	view(); KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = nil, nil, nil
	KH2Sora.FaceYaw = function() return face end
	local function go(speed, n)
		me.GetVelocity = function() return Vector(speed, 0, 0) end
		local v
		for _ = 1, n do me.pos = me.pos + Vector(speed / 60, 0, 0) v = view() end
		return v.angles.y
	end
	check.near(go(189, 30), 0, 0.01, "behind him, running")
	check.near(go(-3.8, 12), 0, 0.01, "the end of a roll")
	face = 40
	check.eq(go(189, 60) > 20, true, "it does turn to where he faces")
	face = nil -- Garry's Mod moves him (water): by the way he goes, as ever
	check.eq(go(189, 200) < 1, true, "back by his way")
	me.pos, me.GetVelocity, cvs.kh2sora_camera_auto, KH2Sora.Pad, KH2Sora.FaceYaw = at, vel, auto, nil, nil
end)

-- D-BOSS-609. EXE: the field camera turns behind the object's own direction (+0x60 / +0x68), held or not. His script lets him float by his stick, read against this very camera
check.run("Saix's claymore: the camera turns behind where he floats, not behind where he looked before he took it; round and round at one speed; any other hold as before", function()
	local at, vel, auto = me.pos, me.GetVelocity, cvs.kh2sora_camera_auto
	cvs.kh2sora_camera_auto = "1"
	local lx, ly, btn = 0, -1, 0
	KH2Sora.Pad = { BTN = { R3 = 1 }, Read = function() return { lx = lx, ly = -ly, rx = 0, ry = 0, r2 = 0, buttons = btn } end }
	me.GetVelocity = function() return Vector(0, 0, 0) end
	local face, float
	local function anew()
		KH2Sora.FaceYaw, KH2Sora.BossFloatYaw = function() return 0 end, function() return float and face or nil end
		KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = function() return true end, function() return true end, function() return 0 end
		view(); KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = nil, nil, nil
		for _ = 1, 3 do view() end
		KH2Sora.FaceYaw, face = function() return nil end, 0 -- held: his own mover does not have him
	end
	local function delta(a, b) return (b - a + 180) % 360 - 180 end
	-- n frames of the float: he turns to where the stick points in the picture of `late` frames ago (the way to the server and back), 30 cm a frame
	local function go(n, late)
		local seen, v, turned = {}, view(), 0
		for i = 1, n do
			seen[#seen + 1] = v.angles.y
			local want = seen[math.max(1, #seen - late)] + math.deg(math.atan2(-lx, -ly))
			face = face + math.max(-8, math.min(8, delta(face, want)))
			local r = math.rad(face); me.pos = me.pos + Vector(math.cos(r) * 11.8, math.sin(r) * 11.8, 0)
			local was = v.angles.y; v = view(); seen.last = delta(was, v.angles.y); turned = turned + seen.last
			seen.most = math.max(seen.most or 0, i > 60 and math.abs(seen.last - (seen.before or seen.last)) or 0); seen.before = seen.last
		end
		return turned, seen
	end
	float = true
	for _, late in ipairs({ 0, 6, 12 }) do
		anew(); lx, ly = 1, 0; local t, s = go(240, late)
		check.eq(t < -60, true, "to the right, as he goes: " .. t); check.eq(s.last < -0.1, true, "and on: " .. s.last); check.eq(s.most < 0.2, true, "evenly, no swinging: " .. s.most)
		lx = -1; anew(); check.near(go(240, late), -t, 2, "to the left the same")
		lx, ly = 0, -1; anew(); check.near(go(120, late), 0, 0.5, "straight ahead: it stands")
	end
	anew(); face = 90; btn = 1; lx, ly = 0, -1; view(); btn = 0; for _ = 1, 120 do view() end
	check.near(delta(view().angles.y, 90), 0, 3, "R3: behind him as he looks now")
	-- any other hold: as before
	float = false; anew(); lx, ly = 1, 0; local _, s = go(240, 6); check.near(s.last, 0, 0.01, "it does not turn: behind where he looked (what is seen of his way is its spring)")
	me.pos, me.GetVelocity, cvs.kh2sora_camera_auto, KH2Sora.Pad, KH2Sora.FaceYaw, KH2Sora.BossFloatYaw = at, vel, auto, nil, nil, nil
end)

check.run("R3 just before a lock-on: the turn behind Sora goes on in the lock-on camera (EXE: the same +0x5C / +0x60)", function()
	local target = { OBBCenter = function() return Vector(0, 0, 36) end, LocalToWorld = function() local v = me.pos + Vector(0, 150, 36); v.ToScreen = function() return { x = 0, y = 0 } end; return v end }
	KH2Sora.HasKeyblade = function() return false end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	local btn = 0
	KH2Sora.Pad = { BTN = { R3 = 1 }, Read = function() return { lx = 0, ly = 0, rx = 0, ry = 0, r2 = 0, buttons = btn } end }
	local vel = me.GetVelocity
	KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = function() return true end, function() return true end, function() return 0 end
	view(); KH2Sora.BossViewOn, KH2Sora.BossHoldView, KH2Sora.DrawYaw = nil, nil, nil
	for _ = 1, 5 do view() end -- behind him, looking along +x
	me.GetVelocity = function() return Vector(0, 200, 0) end -- he faces +y now
	btn = 1; view(); btn = 0; view()
	me.GetLockTarget = function() return target end; cvs.kh2sora_feature_lockon = "1"
	local v
	for _ = 1, 120 do v = view() end
	check.near(v.angles.y, 90, 5, "all the way round")
	me.GetLockTarget, me.GetVelocity, KH2Sora.HasKeyblade, KH2Sora.Pad, cvs.kh2sora_feature_lockon = nil, vel, nil, nil, nil
end)

-- Data Axel plan Task 7: while KH2Sora.BossWatch gives a place (cl_boss.lua) the camera is KH2's mode 3 (EXE): no picture of another file's
local function watching(fn)
	local at
	KH2Sora.BossWatch = function() return at end
	KH2Sora.HasKeyblade, KH2Sora.DrawYaw = function() return false end, function() return 0 end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	V.ToScreen = function() return { x = 0, y = 0 } end
	me.pos = Vector(0, 0, 0); me.alive = false; view(); me.alive = true
	for _ = 1, 60 do view() end
	local ok, err = pcall(fn, function(v) at = v end)
	KH2Sora.BossWatch, KH2Sora.HasKeyblade, KH2Sora.DrawYaw, KH2Sora.Pad, me.GetLockTarget, cvs.kh2sora_feature_lockon = nil, nil, nil, nil, nil, nil
	me.alive = false; view(); me.alive = true
	if not ok then error(err, 0) end
end
local function off(v, at) -- degrees between the view and the way to `at`
	local d = (at - v.origin):Angle()
	return math.max(math.abs((v.angles.y - d.y + 180) % 360 - 180), math.abs(v.angles.p - d.p))
end

check.run("watch: the camera swings to him without a jump and stays on him as he flies; then the field camera goes on from there", function()
	watching(function(set)
		local before = view()
		local at = Vector(150, 220, 60)
		check.eq(off(before, at) > 20, true, "not on him before")
		set(at)
		for i = 1, 240 do
			local v = view()
			check.eq(v.origin:Distance(before.origin) < 25, true, "frame " .. i .. ": a step of " .. v.origin:Distance(before.origin))
			check.eq(v.drawviewer, true); before = v
		end
		check.eq(off(before, at) < 1, true, "on him: " .. off(before, at))
		for i = 1, 60 do at = Vector(150, 220 - i, 60 + i); set(at); before = view() end
		check.eq(off(before, at) < 6, true, "with him: " .. off(before, at))
		set(nil)
		for i = 1, 120 do
			local v = view()
			check.eq(v.origin:Distance(before.origin) < 25, true, "after it, frame " .. i); before = v
		end
		check.near(before.origin:Distance(me.pos) > 100 and 1 or 0, 1, 0, "at its distance from Sora")
	end)
end)

check.run("watch with a lock-on: he is looked at himself, not the point between; afterwards the lock-on camera again", function()
	watching(function(set)
		local at = Vector(300, 0, 200)
		local ent = { GetPos = function() return at end, OBBCenter = function() return Vector() end, LocalToWorld = function() return at end }
		me.GetLockTarget = function() return ent end
		cvs.kh2sora_feature_lockon = "1"
		local v
		for _ = 1, 240 do v = view() end
		local lock = off(v, at)
		check.eq(lock > 5, true, "the lock-on looks between them: " .. lock)
		set(at); for _ = 1, 240 do v = view() end
		check.eq(off(v, at) < 1, true, "watch: " .. off(v, at))
		set(nil); for _ = 1, 240 do v = view() end
		check.near(off(v, at), lock, 0.5, "the lock-on's framing is back")
	end)
end)

check.run("camera_reset: once behind Sora at KH2's distance, at once (D-BOSS-495); one that comes in a watch waits for its end", function()
	watching(function(set)
		local due = false
		KH2Sora.BossCamReset = function() local d = due; due = false; return d end
		local ry, rx = 0, 1
		KH2Sora.Pad = { BTN = { R3 = 1 }, Read = function() return { lx = 0, ly = 0, rx = rx, ry = ry, r2 = 0, buttons = 0 } end }
		for _ = 1, 20 do view() end
		rx = 0
		local v
		for _ = 1, 60 do v = view() end
		check.eq(math.abs(v.angles.y) > 30, true, "turned away by the stick: " .. v.angles.y)
		due = true
		v = view()
		check.near(v.angles.y, 0, 0.5, "behind him again, in the first picture")
		for _ = 1, 120 do v = view() check.near(v.angles.y, 0, 0.5) end
		check.near(math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2) * 2.54, 420, 2)
		set(Vector(0, 300, 40)); for _ = 1, 120 do view() end
		due = true
		for _ = 1, 5 do v = view() end
		check.eq(math.abs(v.angles.y) > 45, true, "still on him")
		set(nil); for _ = 1, 120 do v = view() end
		check.near(v.angles.y, 0, 1, "then behind Sora")
		KH2Sora.BossCamReset = nil
	end)
	KH2Sora.BossCamReset = nil
end)

check.run("camera_warp: the picture jumps with him, field camera and lock-on; without it, it follows", function()
	watching(function(set)
		local due = false
		KH2Sora.BossCamWarp = function() local d = due; due = false; return d end
		for _ = 1, 60 do view() end
		local v = view()
		local was = v.origin.x
		me.pos = me.pos + Vector(1500, 0, 0)
		v = view(); check.eq(v.origin.x - was < 1200, true, "it follows: " .. v.origin.x - was)
		for _ = 1, 400 do v = view() end
		was = v.origin.x
		me.pos = me.pos - Vector(1500, 0, 0)
		due = true
		v = view(); check.near(v.origin.x, was - 1500, 3, "there at once")
		KH2Sora.BossCamWarp = nil
	end)
	KH2Sora.BossCamWarp = nil
end)

check.run("watch with a gun out: the shoulder camera waits, as with a lock-on", function()
	watching(function(set)
		KH2Sora.ShoulderCamOn = function() return true end
		me.SetEyeAngles = function() end
		KH2Sora.ShoulderEye = function() return Vector(-30, -10, 60), false end
		KH2Sora.ShoulderAim = function() return Vector(1, 0, 0), Vector(1, 0, 0) end
		for _ = 1, 60 do view() end
		check.eq(KH2Sora.ShoulderW(), 1)
		set(Vector(0, 300, 40))
		for _ = 1, 60 do view() end
		check.eq(KH2Sora.ShoulderW(), 0)
		set(nil); for _ = 1, 60 do view() end
		check.eq(KH2Sora.ShoulderW(), 1)
		KH2Sora.ShoulderCamOn = nil
		for _ = 1, 60 do view() end
	end)
	KH2Sora.ShoulderCamOn, KH2Sora.ShoulderEye, KH2Sora.ShoulderAim, me.SetEyeAngles = nil, nil, nil, nil
end)

-- Data Axel plan Task 16b: his room has a wall for the camera (BossGen.CAMERA)
local CAM = 675 / 2.54
local function roomed(fn)
	local ring
	KH2Sora.BossRing = function(p) check.eq(p, me) return ring end
	KH2Sora.DrawYaw = function() return 0 end
	local boss = {}
	local function lock(on)
		cvs.kh2sora_feature_lockon = on and "1" or "0"
		me.GetLockTarget = function() return boss end
	end
	V.ToScreen = function() return { x = 0, y = 0 } end
	KH2Sora.BossCenter, KH2Sora.HasKeyblade = function() return Vector(0, 0, 40) end, function() return false end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	me.pos = Vector(0, 0, 0); me.alive = false; view(); me.alive = true
	local ok, err = pcall(fn, function(r) ring = r end, lock)
	KH2Sora.BossRing, KH2Sora.DrawYaw, KH2Sora.BossCenter, KH2Sora.HasKeyblade, me.GetLockTarget, cvs.kh2sora_feature_lockon = nil, nil, nil, nil, nil, nil
	KH2Sora.BossWatch = nil
	me.pos = Vector(0, 0, 0); me.alive = false; view(); me.alive = true
	if not ok then error(err, 0) end
end
local AXEL = { ent = "axel", x = 0, y = 0, z = 0, r = 275.6, stop = 239, cam = CAM }
local function far(v) return math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2) end

check.run("his room's camera wall: locked on and not, all round the rim, the eye stays inside it; Roxas' room has none", function()
	for _, c in ipairs({ { true, 239 }, { false, 239 }, { true, 500 / 2.54 }, { false, 500 / 2.54 } }) do -- (607 cm, his farthest; and at 500 the lock-on's eye is past the wall as well)
		local locked, rim = c[1], c[2]
		roomed(function(put, lock)
			lock(locked)
			local function round(ring)
				put(nil) me.pos = Vector(0, 0, 0) me.alive = false view() me.alive = true
				put(ring)
				local most, step, last = 0, 0, nil
				for i = 1, 900 do
					local a, d = i / 60, math.min(rim, i * 3)
					me.pos = Vector(d * math.cos(a), d * math.sin(a), 0)
					local v = view()
					if i > 60 then most = math.max(most, far(v)) end
					if last and i > 100 then step = math.max(step, v.origin:Distance(last)) end -- (before that the lock-on swings round, far from the wall)
					last = v.origin
				end
				return most, step
			end
			local free, swing = round(nil) -- (at 500 cm the lock-on changes sides on the way round, 17 u a picture at most: its own swing)
			local most, step = round(AXEL)
			check.eq(not locked or free > CAM + 40, true, "without the wall it would be out: " .. free)
			check.eq(most <= CAM + 0.01, true, "the eye at " .. most); check.eq(step < math.max(12, swing + 1), true, "no jump: " .. step .. ", without the wall " .. swing)
			if locked then check.near(most, CAM, 0.05, "at the wall") end
			put({ ent = "roxas", x = 0, y = 0, z = 0, r = 500 })
			local out = 0
			for i = 1, 300 do me.pos = Vector(rim * math.cos(i / 60), rim * math.sin(i / 60), 0) out = math.max(out, far(view())) end
			check.eq(not locked or out > CAM + 60, true, "as before: " .. out)
		end)
	end
end)

check.run("the fight begins, ends and begins with the camera far outside: it goes in and out without a jump", function()
	for _, locked in ipairs({ true, false }) do
		roomed(function(put, lock)
			lock(locked)
			me.pos = Vector(-235, 0, 0) -- (the field camera stands behind him: he looks along +x)
			for _ = 1, 200 do view() end
			local v = view()
			check.eq(far(v) > CAM + 60, true, "outside: " .. far(v))
			local last = v.origin
			local function go(n, why)
				for i = 1, n do
					local w = view()
					check.eq(w.origin:Distance(last) < 12, true, why .. " " .. i .. ": " .. w.origin:Distance(last))
					last = w.origin
				end
				return far({ origin = last })
			end
			put(AXEL); check.eq(go(60, "begins") <= CAM + 0.01, true, "inside within a second")
			put(nil); check.eq(go(200, "ends") > CAM + 60, true, "free again")
			put(AXEL); go(15, "again"); put(nil); go(10, "broken off"); put(AXEL); check.eq(go(60, "and again") <= CAM + 0.01, true)
		end)
	end
end)

check.run("the watch camera stays inside too, there from the first to the last picture. After a hold's own camera: inside from the first picture on", function()
	roomed(function(put, lock)
		lock(true) put(AXEL)
		me.pos = Vector(-235, 0, 0)
		for _ = 1, 200 do view() end
		local last = view().origin
		for i = 1, 400 do
			if i == 1 then KH2Sora.BossWatch = function() return Vector(-330, 60, 40) end end -- (he looks at Axel, who is out in his wall of fire, then across the room)
			if i == 100 then KH2Sora.BossWatch = function() return Vector(100, 0, 40) end end
			if i == 300 then KH2Sora.BossWatch = nil end
			local w = view()
			check.eq(far(w) <= CAM + 0.01, true, i .. ": the eye at " .. far(w)); check.eq(w.origin:Distance(last) < 30, true, i .. ": " .. w.origin:Distance(last)) last = w.origin -- (its own swing when he is suddenly on the other side: 23)
		end
		-- the hold's camera covers this one, then it is gone at once
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = function() return true end, function() return true end
		for _ = 1, 5 do view() end
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = nil, nil
		for i = 1, 30 do check.eq(far(view()) <= CAM + 0.01, true, "picture " .. i) end
		-- or eased over from its last picture, wherever that was
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = function() return true end, function() return true end
		KH2Sora.BossCamLast = function() return { ease = true, eye = Vector(-330, 0, 60), look = Vector(-235, 0, 40), fov = 60, roll = 0 } end
		for _ = 1, 5 do view() end
		KH2Sora.BossViewOn, KH2Sora.BossHoldView = nil, nil
		last = Vector(-330, 0, 60)
		for i = 1, 60 do local w = view() check.eq(w.origin:Distance(last) < 25, true, "eased " .. i .. ": " .. w.origin:Distance(last)) last = w.origin end
		KH2Sora.BossCamLast = nil
		check.eq(far({ origin = last }) <= CAM + 0.01, true)
	end)
end)

check.run("a map's wall nearer than the room's still stops it", function()
	roomed(function(put, lock)
		lock(true) put(AXEL)
		local line = _G.util.TraceLine
		_G.util.TraceLine = boxTrace({ box(-300, -500, -100, -250, 500, 500) })
		me.pos = Vector(-200, 0, 0)
		local ok, err = pcall(function() for i = 1, 200 do local v = view() if i > 60 then check.eq(v.origin.x > -250, true, tostring(v.origin.x)) end end end)
		_G.util.TraceLine = line
		if not ok then error(err, 0) end
	end)
end)

-- the two files together, with exactly what sv_boss.lua sends: a watched hold's end, and a camera_reset in the middle of one. Before the fix of 2026-12-23
-- the side view of D-BOSS-21 came for a moment and the field camera started anew: a cut
check.run("the real cl_boss.lua and this camera: a watched hold begins, ends or is reset without a cut but KH2's own (camera_reset: one, straight to behind Sora)", function()
	local ct, nw2 = 500, {}
	local keep = { CurTime = _G.CurTime, FrameTime = _G.FrameTime, CreateClientConVar = _G.CreateClientConVar }
	_G.CurTime = function() return ct end
	_G.engine, _G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE, _G.MASK_SOLID_BRUSHONLY = { TickInterval = function() return 0.015 end }, 1, 7, 1
	_G.CreateClientConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end
	_G.file, _G.net, _G.ents = { Exists = function() return false end }, { Receive = function() end }, { FindByClass = function() return {} end }
	V.DistToSqr = function(a, b) return (a - b):LengthSqr() end
	local boss = { pos = Vector(150, 220, 0), GetPos = function(s) return s.pos end, GetAngles = function() return Angle(0, 0, 0) end, WorldSpaceCenter = function(s) return s.pos + Vector(0, 0, 60) end }
	local function get(_, k, d) local v = nw2[k] if v == nil then return d end return v end
	local old = { me.GetNW2Int, me.GetNW2Float }
	me.GetNW2Int, me.GetNW2Float, me.GetNW2String, me.GetNW2Entity, me.GetNW2Vector, me.GetYaw = get, get, get, get, get, function() return 0 end
	dofile("addon/kh2sora/lua/kh2sora/cl_boss.lua")
	KH2Sora.HasKeyblade, KH2Sora.DrawYaw = function() return false end, function() return 0 end
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	V.ToScreen = function() return { x = 0, y = 0 } end
	local ok, err = pcall(function()
		for _, how in ipairs({ "end", "reset" }) do
			nw2 = {}
			me.pos = Vector(0, 0, 0); me.alive = false; view(); me.alive = true
			local t0, last, on, cuts = ct + 1, nil, 0, 0
			for i = 1, 420 do
				ct = ct + 1 / 60
				if ct >= t0 and not nw2.kh2sora_cap then
					t0 = ct
					nw2 = { kh2sora_boss = boss, kh2sora_cap = 252, kh2sora_capseq = "axel_cap252", kh2sora_caplen = 600, kh2sora_capt = ct, kh2sora_capon = ct, kh2sora_capat = me.pos, kh2sora_watch = ct }
				elseif i == 250 and how == "end" then
					nw2.kh2sora_cap, nw2.kh2sora_capseq, nw2.kh2sora_caplen, nw2.kh2sora_capt, nw2.kh2sora_capon, nw2.kh2sora_watch, nw2.kh2sora_capat = 0, "", 0, 0, ct, 0, Vector(0, 0, -1e6)
				elseif i == 250 then nw2.kh2sora_watch, nw2.kh2sora_camreset = 0, ct end
				local v = view()
				check.eq(v ~= nil, true, how .. " " .. i .. ": the KH2 camera has the screen all the time")
				if last and how == "reset" and i >= 250 and i < 260 and v.origin:Distance(last.origin) >= 25 then cuts = cuts + 1; check.near(v.angles.y, 0, 0.5, "behind Sora at once")
				elseif last then check.eq(v.origin:Distance(last.origin) < 25, true, ("%s, frame %d: a step of %.0f"):format(how, i, v.origin:Distance(last.origin))) end
				last = v
				if i == 249 then on = off(v, boss:WorldSpaceCenter()) end
			end
			check.eq(on < 1, true, "it was on him: " .. on)
			check.eq(cuts, how == "reset" and 1 or 0)
			if how == "reset" then check.near(last.angles.y, 0, 1, "behind Sora, he is still held") else check.eq(off(last, boss:WorldSpaceCenter()) > 5, true, "off him again") end
		end
	end)
	for k, v in pairs(keep) do _G[k] = v end
	me.GetNW2Int, me.GetNW2Float = old[1], old[2]
	if not ok then error(err, 0) end
end)

check.run("KH2's start scene (Data Axel plan Task 20): the camera under it takes no mouse and no stick from the held player; from his skip on it does", function()
	local num, pad = GetConVarNumber, KH2Sora.Pad
	_G.GetConVarNumber = function(n) return n == "sensitivity" and 3 or 0.022 end
	KH2Sora.Pad = { Read = function() return { buttons = 0, lx = 0, ly = 0, rx = 1, ry = 0, l2 = 0, r2 = 0 } end, BTN = { R3 = 0x80 } }
	local holds = true
	KH2Sora.BossIntroHolds = function() return holds end
	local function turned()
		for _ = 1, 60 do view() end
		local y = view().angles.y
		for _ = 1, 20 do hooks["InputMouseApply/kh2sora_camera"]({ SetViewAngles = function() end }, 200, 0); view() end
		return math.abs((view().angles.y - y + 180) % 360 - 180)
	end
	check.near(turned(), 0, 0.01); holds = false; check.eq(turned() > 5, true)
	_G.GetConVarNumber, KH2Sora.Pad, KH2Sora.BossIntroHolds = num, pad, nil
end)

check.run("on the skateboard the camera follows closer, as KH2's reads his run speed there (20 instead of 8)", function()
	local function lag(run)
		KH2Sora.BoardRun = run and function(p) check.eq(p, me) return run end or nil
		local was, far = me.pos, 0
		me.pos = Vector(0, 0, 0)
		for _ = 1, 120 do view() end
		for i = 1, 60 do me.pos = Vector(i * 4, 0, 0); far = me.pos:Distance(view().origin) end
		me.pos = was; KH2Sora.BoardRun = nil
		return far
	end
	local foot, board = lag(nil), lag(20)
	check.near(lag(8), foot, 0.05, "8 = as on foot")
	check.eq(board > foot + 1 and board < 193, true, "he comes toward it from 193 u away, and it keeps more of that: " .. foot .. " " .. board)
end)

check.run("he is put far away in the dark (Twilight Town's hidden arena): CameraAnew, and it stands behind him in the next picture; without it it flies there. No camera: nothing", function()
	local function away(p, e) return math.sqrt((p.x - e.x) ^ 2 + (p.y - e.y) ^ 2 + (p.z - e.z) ^ 2) end
	KH2Sora.BossIntroOn, KH2Sora.DrawYaw = nil, function() return 90 end
	me.alive = false view() KH2Sora.CameraAnew() me.alive = true
	for _ = 1, 100 do view() end
	local usual = away(me.pos, view().origin)
	me.pos = Vector(-1640, -14138, 101) check.eq(away(me.pos, view().origin) > 5000, true, "it flies")
	me.pos = Vector(0, 0, 4480) KH2Sora.CameraAnew()
	local e = view().origin check.near(away(me.pos, e), usual, 5) check.eq(e.y < me.pos.y - 50, true, "behind him")
	for _ = 1, 30 do check.near(away(me.pos, view().origin), usual, 5) end
	me.pos, KH2Sora.DrawYaw = Vector(0, 0, 0), nil me.alive = false view() me.alive = true
end)

-- the pad through Garry's Mod itself (no kh2pad module): its joystick turns the player's view angles before our CreateMove hook (source-sdk-2013
-- in_main.cpp: mouse, then stick), and with a gun out ours turns them as well
check.run("the engine's stick turn is taken out with the shoulder camera, the mouse stays; nothing of it otherwise", function()
	local num, eye = GetConVarNumber, me.EyeAngles
	math.NormalizeAngle = math.NormalizeAngle or function(a) return (a + 180) % 360 - 180 end -- (GMod's)
	_G.GetConVarNumber = function() return 0.022 end
	KH2Sora.ShoulderCamOn, KH2Sora.ShoulderEye, KH2Sora.ShoulderAim = function() return true end, function() return Vector(-30, -10, 60), false end, function() return Vector(1, 0, 0), Vector(1, 0, 0) end
	local va = Angle(5, 40, 0)
	me.EyeAngles, me.SetEyeAngles = function() return va end, function(_, a) va = a end
	local turns = false
	KH2Sora.EnginePadTurns = function() return turns end
	for _ = 1, 60 do view() end
	check.eq(KH2Sora.ShoulderW(), 1)
	-- one sample of the engine: the mouse, its joystick, our hook. joy = the stick's turn, mouse = the mouse is in use at all
	local function sample(mx, my, joy, mouse)
		local cmd = { a = va }
		function cmd:SetViewAngles(a) self.a = a end
		function cmd:GetViewAngles() return self.a end
		if mouse ~= false then
			check.eq(hooks["InputMouseApply/kh2sora_camera"](cmd, mx, my, Angle(va.p, va.y, 0)), nil, "Garry's Mod's own mouse goes on")
			cmd.a = Angle(va.p + 0.022 * my, va.y - 0.022 * mx, 0)
		end
		cmd.a = Angle(cmd.a.p + joy, cmd.a.y + joy, 0)
		hooks["CreateMove/kh2sora_camera"](cmd)
		va = cmd.a
	end
	sample(100, 0, 0); check.near(va.y, 37.8, 1e-6, "no stick: the mouse alone, untouched")
	sample(0, 0, 3); check.near(va.y, 40.8, 1e-6, "not our way: the engine's turn stays (as before)")
	turns = true
	sample(100, 50, 3); check.near(va.y, 38.6, 1e-6); check.near(va.p, 3 + 1.1, 1e-6)
	view(); sample(0, 0, 3); sample(0, 0, 3); check.near(va.y, 38.6, 1e-6, "twice in one frame")
	view(); sample(0, 0, 3, false); sample(0, 0, 3, false); check.near(va.y, 38.6, 1e-6, "the mouse not in use: as of the last picture")
	KH2Sora.ShoulderCamOn = nil
	va = Angle(0, 90, 0); view()
	check.eq(KH2Sora.ShoulderW() > 0 and KH2Sora.ShoulderW() < 1, true, "on its way out")
	sample(0, 0, 3, false); check.near(va.y, 90, 1e-6, "from where he looks now")
	for _ = 1, 60 do view() end
	local y0 = va.y; sample = nil
	local cmd = { SetViewAngles = function(s, a) s.a = a end }
	check.eq(hooks["InputMouseApply/kh2sora_camera"](cmd, 1, 0, va), true); hooks["CreateMove/kh2sora_camera"](cmd)
	check.eq(cmd.a ~= nil and y0 ~= nil, true, "the KH2 camera gives its own angles, whatever the engine turned")
	KH2Sora.ShoulderCamOn, KH2Sora.ShoulderEye, KH2Sora.ShoulderAim, KH2Sora.EnginePadTurns, me.EyeAngles, me.SetEyeAngles, _G.GetConVarNumber = nil, nil, nil, nil, eye, nil, num
	for _ = 1, 60 do view() end
end)

-- Sephiroth plan Task 6: a room that is not round has a line of its own for the camera
check.run("a square room's camera wall: 5 cm before it, by the way the room lies; begun outside it closes in without a jump", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local edge, cams = {}, {}
	for k = 0, 71 do local a = k * math.pi / 36; local m = math.max(math.abs(math.sin(a)), math.abs(math.cos(a))); edge[k + 1], cams[k + 1] = 400 / m, 500 / m end
	local text = Ring.edge_text(90, edge, cams)
	local boss = { GetRingEdge = function() return text end, GetRingYaw = function() return 90 end }
	local function out(v) return math.max(math.abs(v.origin.x), math.abs(v.origin.y)) end
	roomed(function(put, lock)
		lock(true)
		local function round(from)
			local most, step, last = 0, 0, nil
			for i = from, from + 900 do
				me.pos = Vector(U(300) * math.cos(i / 90), U(300) * math.sin(i / 90), 0)
				local v = view()
				if i > from + 100 then most = math.max(most, out(v)) end
				if last then step = math.max(step, v.origin:Distance(last)) end
				last = v.origin
			end
			return most, step
		end
		local free = round(1) check.eq(free > U(500) + 20, true, "without: " .. free)
		put({ ent = boss, x = 0, y = 0, z = 0, r = 900, cam = 2000 })
		local most, step = round(902)
		check.eq(most <= U(500.6), true, "the eye at " .. most .. " of " .. U(495) .. " (in a corner the other wall may be nearer than 5 cm, as in KH2)"); check.eq(most > U(480), true); check.eq(step < 20, true, "no jump: " .. step)
	end)
end)

-- D-BOSS-505: over a low wall (Xaldin's bridge, the rail round Saix's pit) KH2's two wall tests a frame keep the eye nearer than one
check.run("Sora at a low wall, locked on: the eye goes out over it no farther than KH2's", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local function box(l) return { { l, 2500 }, { l, -2500 }, { -l, -2500 }, { -l, 2500 } } end
	local text = Ring.plan_text(0, { line = box(750), camera = { low = box(750), high = box(1400), from = 160 } })
	local boss = { GetRingEdge = function() return text end, GetRingYaw = function() return 0 end }
	roomed(function(put, lock)
		lock(true)
		KH2Sora.BossCenter = function() return Vector(0, U(-300), U(120)) end
		me.pos = Vector(0, U(679), 0)
		put({ ent = boss, x = 0, y = 0, z = 0, r = 900, cam = 2000 })
		local v
		for _ = 1, 600 do v = view() end
		local out = v.origin.y / U(1)
		check.eq(out > 800 and out < 960, true, "the eye's distance from the middle (KH2's mesh by its rule: 937 cm): " .. out)
	end)
end)

-- D-BOSS-515: Xigbar's walls lean: where his room is drawn the camera meets KH2's own faces (left, up, ahead; cm), each from its open side
check.run("a room whose walls lean: the eye ends 5 cm before the face where the line meets it, low farther out than high; the shape's own faces count too", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local lean = { { -2000, 0, 900, -2000, 1000, 400, 2000, 1000, 400, 2000, 0, 900 } } -- ahead: 9 m at the floor, 4 m ten metres up; it looks back
	local ring = Ring.dress({ x = 10, y = 20, z = 5 }, Ring.shape((function() local t = {} for k = 1, 72 do t[k] = 2000 end return t end)()), 90, 0)
	local F = Ring.faces(lean)
	local s = math.sqrt(1.25) -- (its normal: back 1, down 0.5)
	local function at(up) return Ring.eye_faces(ring, { F }, 10, 20, 5 + U(up), 10, 20 + U(2000), 5 + U(up)) end
	for _, up in ipairs({ 100, 600 }) do
		local x, y, z = at(up)
		check.near(x, 10, 0.01); check.near(y, 20 + U(900 - up / 2 - 5 / s), 0.01); check.near(z, 5 + U(up - 2.5 / s), 0.01)
	end
	check.eq(at(1100), nil, "over it"); check.eq(Ring.eye_faces(ring, { F }, 10, 20 + U(2000), 50, 10, 20, 50), nil, "from behind it is open")
	local floor = Ring.faces({ { -500, 0, -500, -500, 0, 500, 500, 0, 500, 500, 0, -500 } })
	local _, _, z = Ring.eye_faces(ring, { F, floor }, 10, 20, 5 + U(100), 10, 20, 5 - U(100)); check.near(z, 5 + U(5), 0.01)
	for _, bad in ipairs({ {}, { { 1, 2, 3, 4, 5, 6 } }, { { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 } }, { { 0, 0, 0, 0, 0, 1, 0, 0, 2 } }, { { 0, 0, 0, 0, 1, 0, "x", 0, 0 } }, 5 }) do check.eq(Ring.faces(bad), nil) end

	local far = {} for k = 1, 72 do far[k] = 700 end
	local text = Ring.edge_text(90, far, far)
	local boss = { GetRingEdge = function() return text end, GetRingYaw = function() return 0 end }
	roomed(function(put, lock)
		local there
		KH2Sora.ArenaMesh = function(e, n) check.eq(e, boss) check.eq(n or 0, 0) if there then return there, {} end end
		lock(true)
		KH2Sora.BossCenter = function() return Vector(U(-600), 0, 40) end
		me.pos = Vector(U(600), 0, 0)
		put({ ent = boss, x = 0, y = 0, z = 0, r = 900, cam = 2000 })
		local v
		for _ = 1, 400 do v = view() end
		check.near(v.origin.x, U(695), 1, "no such room on the screen: the line")
		there = lean
		for _ = 1, 400 do v = view() end
		local up = v.origin.z / U(1)
		check.near(v.origin.x / U(1), 900 - up / 2 - 5 * s, 1.5, "at the leaning face")
	end)
	KH2Sora.ArenaMesh = nil
end)

-- D-BOSS-496: what stands in a room by itself (Xaldin's statues) holds the camera too, while that room is drawn
check.run("a statue behind Sora: the eye stays before it, from its side and from above; no room drawn: no statue", function()
	local Ring, U = require("kh2sora.core.ring"), require("kh2sora.core.units").khcm_to_u
	local far = {} for k = 1, 72 do far[k] = 1400 end
	local text = Ring.edge_text(90, far, far)
	local boss = { GetRingEdge = function() return text end, GetRingYaw = function() return 0 end }
	-- left of the middle, 2 m to 4 m: x = ahead, y = left
	local list = { { 620, 200, -150, 400, -150, 400, 150, 200, 150 } }
	roomed(function(put, lock)
		local there
		KH2Sora.ArenaBodies = function(e) check.eq(e, boss) return there end
		lock(true)
		KH2Sora.BossCenter = function() return Vector(0, U(-600), 40) end
		me.pos = Vector(0, 0, 0)
		put({ ent = boss, x = 0, y = 0, z = 0, r = 900, cam = 2000 })
		local v
		for _ = 1, 400 do v = view() end
		check.eq(v.origin.y > U(200), true, "without: " .. v.origin.y)
		there = list
		for _ = 1, 100 do v = view() end
		check.eq(v.origin.y < U(196) and v.origin.y > U(150), true, "with: " .. v.origin.y)
		-- D-BOSS-600: KH2's own faces have the statue in them, as it leans; the upright one of a build without them is not asked then
		KH2Sora.ArenaMesh = function() return { { -900, 0, 9000, 900, 0, 9000, 900, 500, 9000, -900, 500, 9000 } } end
		for _ = 1, 400 do v = view() end
		check.eq(v.origin.y > U(200), true, "KH2's faces alone: " .. v.origin.y)
		KH2Sora.ArenaMesh = nil
	end)
	KH2Sora.ArenaBodies = nil
	local ring = Ring.dress({ x = 10, y = 20, z = 5 }, Ring.shape(far), 90, 0)
	local B = Ring.bodies(list)
	check.eq(Ring.eye_bodies(ring, B, 10, 20, 50, 10, 20 + U(500), 50), nil, "that way is ahead: free")
	local x, y, z = Ring.eye_bodies(ring, B, 10, 20, 50, 10 - U(500), 20, 50)
	check.near(x, 10 - U(195), 0.01); check.near(y, 20, 0.01); check.near(z, 50, 0.01)
	x, y, z = Ring.eye_bodies(ring, B, 10 - U(300), 20, 5 + U(800), 10 - U(300), 20, 5 + U(100))
	check.near(z, 5 + U(625), 0.01, "from above: on its top"); check.near(x, 10 - U(300), 0.01)
	check.eq(Ring.eye_bodies(ring, B, 10, 20, 5 + U(700), 10 - U(500), 20, 5 + U(700)), nil, "over it")
	check.eq(Ring.eye_bodies(ring, B, 10 - U(300), 20, 50, 10, 20, 50), nil, "out of it: faces hold from their open side only")
	for _, bad in ipairs({ {}, { { 620, 1, 2 } }, { { 620, 0, 0, 1, 1, 2, 2 } }, { { 620, 0, 0, 1, "x", 2, 2 } }, 5 }) do check.eq(Ring.bodies(bad), nil) end
	check.eq(Ring.bodies(nil), nil)
end)
