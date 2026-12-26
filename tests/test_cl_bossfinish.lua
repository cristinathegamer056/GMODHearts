-- cl_boss.lua's finish A (plan 3 Task 6, spec rule 10) under small GMod stubs: the server's "kh2sora_boss_finish"
-- message; the flash, the finish sound (se000 #23, gen/sounds.lua ui "boss_finish") and the blur on a fighter's screen
-- only; his song held to the end of the scene (cl_music.lua asks KH2Sora.BossFinishSong). No KH2 data.
local check = require("lib.check")

local logs, hooks, recv, inq, played, blurs, rects = {}, {}, {}, {}, {}, {}, {}
local now = 100
_G.GetConVar = function() return nil end
_G.CreateClientConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end
_G.CurTime = function() return now end
_G.RealTime = function() return now end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function V:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:Angle() return { p = 0, y = math.deg(math.atan2(self.y, self.x)), r = 0 } end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
local white, wall = nil, nil
_G.MASK_SOLID, _G.MASK_SOLID_BRUSHONLY = 1, 2
_G.util = { TraceHull = function(t)
	if wall == "in" then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end
	local f = wall or 1
	return { Hit = f < 1, Fraction = f, HitPos = t.start + (t.endpos - t.start) * f, HitNormal = Vector(0, 0, 0) }
end, TraceLine = function() return { Hit = false } end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.file = { Exists = function() return false end }
local widths, start = {}, 0
_G.game = { SinglePlayer = function() return true end }
local gen = { motions = {}, fx = { el = { [0] = { bone = 120 } } }, finish = {} }
_G.net = { Receive = function(n, fn) recv[n] = fn end, ReadUInt = function(bits)
	widths[#widths + 1] = bits; return table.remove(inq, 1) end, ReadFloat = function() return start end }
local me = { id = 7 }
function me:UserID() return self.id end
me.nw2, me.alive = {}, true
function me:GetNW2Float(k, d) return self.nw2[k] or d end
me.GetNW2Int, me.GetNW2String, me.GetNW2Vector = me.GetNW2Float, me.GetNW2Float, me.GetNW2Float
function me:GetNW2Entity() return nil end
function me:Alive() return self.alive end
function me:GetPos() return Vector(10, 0, 0) end
_G.LocalPlayer = function() return me end
local bossEnt = { GetBossName = function() return "roxas" end, yaw = 180 }
function bossEnt:LookupBone() return nil end
function bossEnt:GetPos() return Vector(100, 0, 0) end
function bossEnt:GetAngles() return Angle(0, self.yaw, 0) end
_G.Entity = function(i) return i == 140 and bossEnt or nil end
_G.DrawMotionBlur = function(a, b, c) blurs[#blurs + 1] = { a, b, c } end
_G.surface = { SetDrawColor = function(r, g, b, a) rects[#rects + 1] = { r, g, b, a } end, DrawRect = function() end }
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	GenLoad = { read = function(_, rel) return (rel:find("boss_roxas", 1, true) or rel:find("boss_axel", 1, true)) and gen or nil end },
	Sound = { play_ui = function(name) played[#played + 1] = name; return "se/se000.win32.scd#23" end },
	WhiteAdd = function(id, fn) if id == "bossfinish" then white = fn else check.eq(id, "bossintro") end end,
	CameraOn = function() return me.cam ~= false end, DrawOrigin = function() return Vector(10, 0, 0) end, DrawYaw = function() return me.yaw or 0 end,
}
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()

local function finish(ids)
	start = now -- the scene's start (server time)
	inq = { 140, #ids }
	for _, id in ipairs(ids) do inq[#inq + 1] = id end
	recv.kh2sora_boss_finish()
	for _, id in ipairs(ids) do if id == 7 then me.nw2.kh2sora_finish = start end end -- (the server holds the fighters)
end
local function frame(dt)
	now = now + (dt or 1 / 60)
	hooks["RenderScreenspaceEffects/kh2sora_bossfinish"]()
	local a = white() or 0
	if a > 0 then rects[#rects + 1] = a end
end

check.run("Task 6: a watcher (not in the list): no flash, no sound, no blur, no song", function()
	widths = {}
	finish({ 3, 4 })
	check.eq(table.concat(widths, ","), "16,8,32,32", "fix round 1: the count is 8 bits")
	for _ = 1, 200 do frame() end
	check.eq(#played, 0); check.eq(#blurs, 0); check.eq(#rects, 0)
	check.eq(KH2Sora.BossFinishSong(), nil)
end)

check.run("Task 6: a fighter: the finish sound at once, the flash from white, the blur, his song held to the end of the white", function()
	finish({ 3, 7 })
	check.eq(KH2Sora.BossFinishSong(), "066", "his song (DATA eh21.ard Bgm 66 66) to the end of the scene, no gap before it")
	frame(0)
	check.eq(#played + #rects, 0, "his body is not drawn beaten yet (one tick): nothing on the screen either")
	frame(0.015) -- GFR 0 on his body's drawn time
	check.eq(table.concat(played, ","), "boss_finish")
	check.eq(logs[#logs]:find("^BOSS finish screen sound=se/se000.win32.scd#23 burst=0 cams=none$") ~= nil, true, logs[#logs])
	check.eq(KH2Sora.BossFinishSong(), "066")
	check.eq(#rects, 1, "the flash"); check.near(rects[1], 1, 1e-2)
	frame(); frame(); frame()
	check.eq(#rects, 2, "one event frame (2 GFR)")
	local first
	for f = 4, 600 do
		local n = #rects
		frame()
		if f == 577 then me.nw2.kh2sora_finish = 0 end -- (the server lets them go)
		check.near(#rects > n and rects[#rects] or 0, f <= 420 and 0 or f < 547 and (f - 420) / 127 or f <= 577 and 1 or (614 - f) / 37, 0.03, "white at " .. f)
		if #blurs > 0 and not first then first = f end
	end
	check.eq(first, 144)
	check.eq(#blurs, 577 - 144, "blur to the end")
	check.eq(KH2Sora.BossFinishSong(), "066")
	for _ = 1, 16 do frame() end
	check.eq(white() or 0, 0); check.eq(KH2Sora.BossFinishSong(), nil, "the scene is over")
end)

-- D-BOSS-70 / -73. The two events of his defeat, made up: 1 = the player from GFR 0, the boss from 50; 2 = the player
local function one(v) return { { 0, 1, v, 0, 0 } } end
local function ev(on, ex, ey, ez) return { len = 100, on = on, fades = {}, ease = false, shots = { { 0, 200, { one(ex), one(ey), one(ez), one(0), one(0), one(0), one(0), one(43.6) } } } } end
local FIN = { ev({ { 0, 1 }, { 50, 2 } }, 0, 0, -262.5), ev({ { 0, 1 } }, 0, 525, 0) }
local function view() return hooks["CalcView/kh2sora_boss_view"](me, Vector(), Angle(0, 0, 0), 90) end
local function to(g) frame(start + g / 60 + 0.015 - now) end
local function begin() me.nw2, me.alive, me.cam, me.yaw, wall, bossEnt.yaw, gen.finish[1], gen.finish[2] = {}, true, nil, 0, nil, 180, FIN[1], FIN[2]; finish({ 7 }) end
local u = require("kh2sora.core.units").khcm_to_u

check.run("the cameras: behind him, from 50 GFR behind the boss (his facing at the cut stays), from 310 over the player; the KH2 camera steps aside", function()
	begin()
	check.eq(view(), nil, "not before his body is drawn beaten")
	to(1); local v = view()
	check.near(v.origin.x, 10 - u(262.5), 1e-3); check.near(v.origin.y, 0, 1e-3); check.eq(v.drawviewer, true); check.eq(KH2Sora.BossViewOn(), true); check.eq(KH2Sora.BossHoldView(), true)
	me.yaw = 90; to(30); check.near(view().origin.x, 10 - u(262.5), 1e-3, "his turn does not move it")
	to(60); check.near(view().origin.x, 100 + u(262.5), 1e-3)
	bossEnt.yaw = 0; to(200); check.near(view().origin.x, 100 + u(262.5), 1e-3)
	to(320); v = view(); check.near(v.origin.x, 10, 1e-3); check.near(v.origin.z, u(525), 1e-3)
	to(560); check.eq(view() ~= nil, true); to(580); check.eq(view(), nil, "over under the full white")
end)

check.run("no camera: the KH2 camera off (only the white), a build without them, a watcher, his boss not there", function()
	begin(); me.cam = false; to(60); check.eq(view(), nil); to(560); check.near(white(), 1, 1e-6)
	begin(); gen.finish[1], gen.finish[2] = nil, nil; to(60); check.eq(view(), nil)
	begin(); bossEnt.removed = true; to(60); check.eq(view(), nil); to(320); check.eq(view() ~= nil, true, "the player's own shot does not need him"); bossEnt.removed = nil
	to(700); me.nw2 = {}; finish({ 3 }); to(60); check.eq(view(), nil); check.eq(white() or 0, 0)
end)

check.run("a wall: in front of it; too little room, or its middle in something: that shot is the KH2 camera's, all of it", function()
	begin(); wall = 0.7; to(10)
	local v = view()
	local full = (Vector(10 - u(262.5), 0, 0) - Vector(10, 0, u(85))):Length()
	check.near((v.origin - Vector(10, 0, u(85))):Length(), 0.7 * full, 1e-3)
	wall = 0.1; to(20); check.eq((view().origin - Vector(10, 0, u(85))):Length() < 12, true, "the same shot goes on, as near as it gets")
	to(55); check.eq(view(), nil, "no room for this one"); wall = nil; to(80); check.eq(view(), nil, "not half way through it")
	to(320); check.eq(view() ~= nil, true)
	begin(); wall = "in"; to(5); check.eq(view(), nil)
end)

-- D-BOSS-111: both files have record 0x46, so KH2 tests these cameras against the room's own mesh too (DATA; EXE)
check.run("his room's camera wall: no shot stands outside of it, on the line from what it looks at; not the map's business, so never 'no room'; Roxas' room has none", function()
	local name = bossEnt.GetBossName
	local ring = { GetRingR = function() return u(700) end, GetRingX = function() return 10 + u(600) end, GetRingY = function() return 0 end, GetRingZ = function() return 0 end }
	for k, f in pairs(ring) do bossEnt[k] = f end -- (its middle 6 m ahead of him: he stands near the rim, his back to it)
	begin(); to(10); check.near(view().origin.x, 10 - u(262.5), 1e-3, "Roxas")
	bossEnt.GetBossName = function() return "axel" end
	begin(); to(10)
	local v = view(); check.near(v.origin.x, 10 - u(75), 1e-3, "675 from the middle"); check.near(v.origin.z, 0, 1e-3)
	check.near(v.angles.y, 0, 1e-6, "still at him")
	begin(); wall = 0.9; to(10); check.near(view().origin.x, 10 - u(75), 1e-3, "the nearer one wins"); wall = nil
	to(320); check.near(view().origin.z, u(525), 1e-3, "inside: as it was")
	for k in pairs(ring) do bossEnt[k] = nil end
	begin(); to(10); check.near(view().origin.x, 10 - u(262.5), 1e-3, "his ring is not here yet")
	bossEnt.GetBossName = name
end)

check.run("broken off (dead, a cleanup, a new fight ..): the camera ends at once, the white fades out from where it was", function()
	begin(); to(480); local a = white(); check.near(a, 60 / 127, 1e-2)
	me.nw2.kh2sora_finish = 0
	check.eq(view(), nil); check.near(white(), a, 1e-2)
	to(498.5); check.near(white(), a / 2, 2e-2); to(520); check.eq(white() or 0, 0); check.eq(KH2Sora.BossFinishSong(), nil)
	begin(); to(200); me.nw2.kh2sora_finish = 0; check.eq(white() or 0, 0); check.eq(view(), nil); check.eq(KH2Sora.BossFinishSong(), nil, "no white yet: over at once")
end)

-- D-BOSS-74. KH2 stops and slows every effect in the scene (EXE); ours: on a fighter's screen all of Sora's, on any other only the fighters' own
check.run("Sora's effects stand and crawl with the scene: all on a fighter's screen, elsewhere only those of the ones in it", function()
	local A, B = { nw2 = {} }, { nw2 = {} }
	for _, p in ipairs({ A, B }) do p.GetNW2Float = me.GetNW2Float end
	_G.player = { GetAll = function() return { me, A, B } end }
	KH2Sora.BossScene = function(p) return require("kh2sora.core.bossfinish").held(p:GetNW2Float("kh2sora_finish", 0), now) end
	local got = {}
	KH2Sora.FxHold = function(who, d) got[#got + 1] = { d, who({ owner = A }), who({ follow = A }), who({ owner = B }), who({}) } end
	local think = hooks["Think/kh2sora_bossfinish"]
	me.nw2 = {}; now = now + 1; think()
	A.nw2.kh2sora_finish = now
	now = now + 0.1; think()
	check.eq(#got, 1); check.near(got[1][1], 0.1, 1e-6)
	check.eq(table.concat({ tostring(got[1][2]), tostring(got[1][3]), tostring(got[1][4]), tostring(got[1][5]) }, " "), "true true false false", "a watcher's screen")
	me.nw2.kh2sora_finish = A.nw2.kh2sora_finish
	now = now + 0.1; think(); check.eq(got[2][4] and got[2][5], true, "a fighter's")
	now = now + 100; think(); now = now + 0.1; think(); check.eq(#got, 2, "over")
	KH2Sora.FxHold = nil; me.nw2 = {}
end)

check.run("Task 6: the cores the client needs are sent to it (AddCSLuaFile)", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	for _, n in ipairs({ "bossfinish", "bossgen", "bossdraw", "music" }) do
		check.eq(init:find('\n%s*AddCSLuaFile%("kh2sora/core/' .. n .. '%.lua"%)') ~= nil, true, n)
	end
end)
