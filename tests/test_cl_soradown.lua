-- cl_soradown.lua under small GMod stubs (D-BOSS-81 / 82): the beaten Sora's own screen: KH2's camera on the slow clock, the white, the smear and
-- the sound once; a press or GMod's death ends it, and the white goes back to the picture. Another player's screen: nothing.
local check = require("lib.check")
local hooks, whites, played, blurs, now, hit = {}, {}, {}, 0, 100, nil
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.UnPredictedCurTime = function() return now end
_G.CurTime = function() return now end
_G.IsValid = function(e) return e ~= nil end
_G.MASK_SOLID = 1
local VM = {}
VM.__index = VM
VM.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function VM:Angle() return { p = 0, y = math.deg(math.atan2(self.y, self.x)), r = 0 } end
_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
_G.util = { TraceLine = function(t) return hit and { Hit = true, StartSolid = hit == "in", HitPos = Vector(9, 9, 9), HitNormal = Vector(0, 0, 1) } or { Hit = false } end }
_G.DrawMotionBlur = function() blurs = blurs + 1 end
local down, camera = 0, true
local me = { GetPos = function() return Vector(100, 200, 0) end, GetNW2String = function() return "roxas" end }
_G.LocalPlayer = function() return me end
local line = function(v) return { { 0, 1, v, 0, 0 } } end
local cam = { len = 42, ease = false, fades = {}, shots = { { 0, 60, { line(0), line(100), { { 0, 1, 700, 0, 0 }, { 85, 1, 400, 0, 0 }, { 512, 1, 400, 0, 0 } },
	line(0), line(120), line(0), line(0), line(41.5) } } } }
local gen = cam
_G.KH2Sora = { Log = function() end, DownT0 = function(p) return p == me and down or 0 end, DrawYaw = function() return 0 end,
	WhiteAdd = function(id, fn) whites[id] = fn end, CameraOn = function() return camera end,
	BossGameover = function(n) return n == "roxas" and gen or nil end,
	Sound = { play_ui = function(n) played[#played + 1] = n end } }
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_soradown.lua"))()
local white = whites.sorawhite
local function frame() hooks["RenderScreenspaceEffects/kh2sora_soradown"](); return white() or 0, KH2Sora.DownView() end

check.run("not down: nothing of it", function()
	local w, v = frame(); check.eq(w, 0); check.eq(v, nil); check.eq(blurs, 0); check.eq(#played, 0)
end)

check.run("down: the sound once, the smear, the camera in front of him on the slow clock, white from 2.2 s", function()
	down = now
	local _, v = frame()
	check.eq(played[1], "game_over"); check.eq(blurs, 1)
	check.eq(v.drawviewer, true); check.near(v.origin.x - 100, 700 / 2.54, 40, "ahead of him (he looks along +x)"); check.eq(v.origin.x > 100, true)
	local x0 = v.origin.x
	now = down + 1
	local w; w, v = frame()
	check.eq(w, 0); check.eq(v.origin.x < x0, true)
	-- 60 GFR = 13.2 of the event's: past the key at 85 / 512 s (10 GFR)
	local x1 = v.origin.x; now = down + 2; w, v = frame(); check.near(v.origin.x, x1, 1e-6)
	now = down + 182 / 60; check.near(frame(), 0.5, 1e-6)
	now = down + 239 / 60; check.eq(frame(), 1); check.eq(#played, 1)
end)

check.run("GMod's death under the white: back to the picture in 37 GFR; then nothing", function()
	down = 0
	local w, v = frame(); check.eq(w, 1); check.eq(v, nil)
	now = now + 18.5 / 60; check.near(frame(), 0.5, 1e-6)
	now = now + 20 / 60; check.eq(frame(), 0); check.eq(frame(), 0)
end)

check.run("a wall, no room, no camera in this build, KH2's camera off; a second time is a new one", function()
	now = now + 5; down = now
	hit = "wall"; local _, v = frame(); check.eq(v.origin.x, 9)
	hit = "in"; _, v = frame(); check.eq(v, nil, "the KH2 camera")
	hit = nil; camera = false; _, v = frame(); check.eq(v, nil); camera = true
	check.eq(#played, 2)
	now = now + 5; down, gen = now, nil; _, v = frame(); check.eq(v, nil, "an older build"); check.eq(#played, 3); gen = cam
	now = now + 100 / 60; frame(); down = 0
	check.eq(frame(), 0, "he pressed before the white: none")
end)

check.run("D-BOSS-111: the room's camera wall holds this camera too (its file has record 0x46), for the boss who beat him", function()
	now = now + 5; down = now
	local asked
	KH2Sora.BossRoomEye = function(name, look, eye) asked = { name, look, eye }; return Vector(1, 2, 3) end
	local _, v = frame()
	check.eq(asked and asked[1], "roxas"); check.near(asked[2].z, 120 / 2.54, 1e-6, "from what it looks at"); check.eq(v.origin.x, 1)
	hit = "wall"; frame(); check.eq(asked[3].x, 9, "the map's wall first"); hit = nil
	KH2Sora.BossRoomEye = nil; down = 0; frame()
end)

check.run("D-BOSS-84: his own effects are slowed with him, on every screen; a friend's are not", function()
	local other, t0 = {}, 0
	KH2Sora.DownT0 = function(p) return p == other and t0 or 0 end
	_G.player = { GetAll = function() return { me, other } end }
	local got = {}
	KH2Sora.FxHold = function(who, d) got[#got + 1] = { d, who({ owner = other }), who({ follow = other }), who({ owner = me }), who({}) } end
	local think = hooks["Think/kh2sora_soradown"]
	think(); now = now + 1; think(); check.eq(#got, 0)
	t0 = now
	now = now + 0.1; think(); check.eq(#got, 0, "the first 8 GFR")
	now = t0 + 1; think(); now = now + 0.1; think()
	check.near(got[#got][1], 0.09, 1e-6); check.eq(got[#got][2] and got[#got][3], true); check.eq(got[#got][4] or got[#got][5], false)
	t0 = 0; local n = #got; now = now + 1; think(); check.eq(#got, n)
end)
