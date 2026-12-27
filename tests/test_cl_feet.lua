-- cl_feet.lua: who, when, and the bones it sets
local check = require("lib.check")
local Feet, Board = require("kh2sora.core.feet"), require("kh2sora.core.board")
local cv = { kh2sora_feet = 2, kh2sora_feature_feet = 1 }
local frame, lines, ground, tread = 0, {}, function() return 0, 1 end, nil
local VM = {}; VM.__index = VM
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function VM:DistToSqr(o) return (self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2 end
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
local env = setmetatable({}, { __index = _G })
env.CLIENT, env.MASK_SOLID, env.MOVETYPE_VPHYSICS, env.Vector = true, 1, 6, V
local hulls = 0
env.MASK_PLAYERSOLID, env.util = 2, { TraceHull = function() hulls = hulls + 1 return { Entity = env.carries or env.NULL } end }
env.NULL = { IsWorld = function() return false end, gone = true }
env.IsValid = function(e) return e ~= nil and not e.gone end
env.include = function(f) return f:find("feet") and Feet or f:find("board") and Board or { is = function(e) return e.actor == true end } end
env.CreateClientConVar = function(n) return { GetInt = function() return cv[n] end, GetBool = function() return cv[n] ~= 0 end } end
env.GetConVar = env.CreateClientConVar
env.FrameNumber, env.FrameTime, env.MainEyePos = function() return frame end, function() return 1 / 60 end, function() return V(0, 0, 50) end
local hooks = {}
env.hook = { Add = function(n, _, g) hooks[n] = g end }
env.KH2Sora = { Log = function() end, MapLine = function(a)
	lines[#lines + 1] = a.town or "body"; env.filter = a.filter
	local h, nz = (a.town and tread or ground)(a.start.x, a.start.y)
	if h > a.start.z or h < a.endpos.z then return { Hit = false } end
	return { Hit = true, HitPos = V(a.start.x, a.start.y, h), HitNormal = V(0, 0, nz) }
end }
local K = env.KH2Sora
local other
env.LocalPlayer = function() return not other and env.me end
local f = assert(loadfile("addon/kh2sora/lua/kh2sora/cl_feet.lua")); setfenv(f, env); f()

local NAMES, PAR = { "b000", "b011", "b012", "b013", "b040", "b041", "b042" }, { -1, 0, 1, 2, 0, 4, 5 }
local world = { IsWorld = function() return true end, GetClass = function() return "worldspawn" end }
local function body(at)
	local e = { sets = 0, asked = 0 }
	local function m(x, z) return { 1, 0, 0, x, 0, 1, 0, 0, 0, 0, 1, z } end
	function e:pose() local x, z = at.x, at.z self.B = { [0] = m(x, z + 36), m(x + 4, z + 34), m(x + 5.5, z + 20), m(x + 4, z + 6), m(x - 4, z + 34), m(x - 2.5, z + 20), m(x - 4, z + 6) } end
	function e:GetModel() return "x" end function e:GetBoneCount() return #NAMES end function e:GetBoneName(i) return NAMES[i + 1] end function e:GetBoneParent(i) return PAR[i + 1] end
	function e:AddCallback(n, g) check.eq(n, "BuildBonePositions"); check.eq(self.cb, nil, "once"); self.cb = g return 7 end
	function e:RemoveCallback(_, id) check.eq(id, 7) self.cb = nil end
	function e:GetPos() return at end
	function e:GetBoneMatrix(i) self.asked = self.asked + 1 local b = self.B[i] return b and { Unpack = function() return unpack(b) end, SetUnpacked = function(s, ...) s.v = { ... } end } end
	function e:SetBoneMatrix(i, x) self.sets = self.sets + 1 for k = 1, 12 do self.B[i][k] = x.v[k] end end
	function e:build() self:pose() self.sets, self.asked = 0, 0 if self.cb then self.cb(self) end return self end
	return e
end
local function sora() local at = V(); local p = body(at); p.at, p.pick, p.floor = at, { mode = "idle" }, true
	function p:OnGround() return self.floor end function p:Alive() return true end function p:GetGroundEntity() return self.on or world end env.me = p return p end
local function draw(p, x, z, n) local low; for _ = 1, n or 1 do frame = frame + 1; low = K.FeetFloor(p, p.pick, V(x, 0, z)); p.at.x, p.at.z = x, z - low; lines = {}; p:build() end return low end

check.run("flat ground: he stands where he stood, his bones as the engine has them", function()
	local p = sora(); ground, tread = function() return 0, 1 end, nil; tread = ground
	check.eq(draw(p, 0, 0, 30), 0); check.eq(p.sets, 0); check.eq(p.asked, 6, "only hip, knee and ankle are looked at"); check.eq(table.concat(lines, ","), "attack,attack", "one line a foot, on KH2's treads")
end)

check.run("a slope: down onto it, the uphill foot raised, the other as it is", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = ground
	local low = draw(p, 0, 6.4, 60); check.near(low, 6.4, 0.05); check.eq(p.sets, 3)
	check.near(p.B[3][12], 1.6 + 15 / 2.54, 0.02, "the ankle a sole over the ground"); check.near(p.B[6][12], 6, 0.05, "the downhill foot hangs, as KH2's"); check.eq(p.B[2][4] > 5.5, true, "the knee goes forwards")
	frame = frame + 1; K.FeetFloor(p, p.pick, V(0, 0, 6.4)); local n = #lines; K.FeetFloor(p, p.pick, V(0, 0, 6.4)); check.eq(#lines, n, "asked twice in a picture: the same answer")
	lines = {}; p:build(); p:build(); p:build(); check.eq(#lines, 2, "shadow, mirror and picture: the ground is asked once")
	p.at.z = 6.4; p:build(); check.eq(p.sets, 0, "where the engine has him he is not drawn: nothing to do")
end)

check.run("KH2's town: his body on the ramp, his foot on the tread", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = function(x) return x > 2 and 3 or -5, 1 end
	draw(p, 0, 6.4, 60); check.near(p.B[3][12], 3 + 15 / 2.54, 0.02)
end)

check.run("a full network update makes the player anew on this screen: his feet go on (live, 2026-12-26: they had stopped for good)", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = ground; draw(p, 0, 6.4, 60); check.eq(p.sets, 3)
	hooks.EntityRemoved(p); check.eq(p.cb, nil, "never two of them"); draw(p, 0, 6.4, 60); check.eq(p.sets, 3)
end)

check.run("nothing under his middle as he lands (a railing, an invisible floor of the map): no error, he stays where he is; review", function()
	local p = sora(); ground = function() return -1e9, 1 end; tread = ground; check.eq(draw(p, 0, 60, 60), 0); check.eq(draw(p, 1, 60, 60), 0)
	ground = function(x) return 58, 1 end; tread = ground; check.near(draw(p, 2, 60, 60), 2, 0.05)
end)

check.run("a low wall beside him: no foot goes higher than he can step", function()
	local p = sora(); local wall = 22; ground = function() return 0, 1 end; tread = function(x) return x > 2 and wall or 0, 1 end
	local ml = K.MapLine; K.MapLine = function(a) local r = ml(a) if a.start.x > 2 and a.town and a.start.z < wall then return { Hit = true, StartSolid = true, HitPos = a.start, HitNormal = V(0, 0, 1) } end return r end
	draw(p, 0, 0, 60); check.near(p.B[3][12], 6, 0.05, "22 u: no"); wall = 16; draw(p, 0, 0, 60); check.near(p.B[3][12], 16 + 15 / 2.54, 0.05, "16 u: yes"); K.MapLine = ml
end)

check.run("another player: the engine says \"world\" for him whatever carries him (seen on a real client), so his box asks for it (a friend on a moving crate is not drawn inside it)", function()
	local crate = { z = 0, IsWorld = function() return false end, GetPos = function(s) return V(0, 0, s.z) end, GetClass = function() return "prop_physics" end }
	local p = sora(); p.on = world; other = true; env.carries = crate; ground = function() return 30, 1 end; tread = ground; hulls = 0; draw(p, 0, 30, 60)
	check.eq(env.filter(crate), true, "it counts as ground"); check.eq(hulls <= 11, true, "ten times a second: " .. hulls)
	ground = function(x) return 30 + x * 0.4, 0.93 end; tread = ground; draw(p, 0, 36.4, 60); check.eq(p.sets, 3); for i = 1, 20 do crate.z = i draw(p, 0, 36.4, 1) end; check.eq(p.sets, 0, "it moves: no feet"); env.carries, other = nil, nil
end)

check.run("a line within a line (a body worked out while the engine looks for the ground): none, and each begins with our own filter", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = ground; draw(p, 0, 6.4, 60)
	local ml, deep, most, own = K.MapLine, 0, 0, env.filter
	K.MapLine = function(a) deep = deep + 1 most = math.max(most, deep) check.eq(a.filter, own); a.filter = 1 if deep < 5 then frame = frame p:build() end local r = ml(a) deep = deep - 1 return r end
	p.at.x = p.at.x + 1; draw(p, 1, 6.8, 3); K.MapLine = ml; check.eq(most, 1)
end)

check.run("a map's high steps: the tip of his shoe counts as well (it was in the next step, live 2026-12-26); exactly KH2 (2) and on a slope only the ankle", function()
	local function stands(where, f)
		local p = sora(); p.on = where; p.GetModel = function() return "toes" end; p.GetBoneCount = function() return 9 end
		p.GetBoneName = function(_, i) return ({ [7] = "b017", [8] = "b046" })[i] or NAMES[i + 1] end; p.GetBoneParent = function(_, i) return i == 7 and 3 or i == 8 and 6 or PAR[i + 1] end
		local pose = p.pose; function p:pose() pose(self) local x, z = self.at.x, self.at.z; self.B[7] = { 1, 0, 0, x + 10.3, 0, 1, 0, 0, 0, 0, 1, z + 3.2 }; self.B[8] = { 1, 0, 0, x + 2.3, 0, 1, 0, 0, 0, 0, 1, z + 3.2 } end
		ground = f; tread = f; draw(p, 0, 0, 60); return p.B[3][12], p.B[6][12], p.at.z, (p.B[7][12] - p.B[3][12] + 2.8) / 6.3
	end
	local sole = 15 / 2.54
	local function step(x) return x > 12 and 9 or 0, 1 end -- the right ankle at 4, the tip of its shoe at 13.45; the left one's at 5.45
	cv.kh2sora_feet = 1; local z, t; local right, left = stands(world, step); check.near(right, 9 + sole, 0.1); check.near(left, 6, 0.15)
	cv.kh2sora_feet = 2; right, left, z, t = stands(world, function(x) return x * 0.4, 0.93 end); check.near(t, 0, 1e-6, "KH2's shoe stays level"); right = stands(world, step); check.near(right, 6, 0.15, "KH2's rule alone"); cv.kh2sora_feet = 1
	right, left, z, t = stands(world, function(x) return x * 0.4, 0.93 end); check.near(t, 0.4, 0.09, "his shoe lies on it"); check.near(right - z, 4 * 0.4 + sole, 0.1, "a slope: under the ankle"); cv.kh2sora_feet = 2
end)

check.run("both feet on the ground (3): he goes down for the lower one, each foot by its own ground", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = ground; cv.kh2sora_feet = 3
	local low = draw(p, 0, 6.4, 200); check.near(low, 6.4 + 1.6, 0.1); check.near(p.B[3][12], 6 + 1.6, 0.15); check.near(p.B[6][12], 6 - 1.6, 0.15); cv.kh2sora_feet = 2
end)

check.run("both feet on the ground (3) while he runs: as in KH2, not pressed down (up to 20 u on the town's stairs, 2026-12-26)", function()
	ground = function(x) return x * 0.4, 0.93 end; tread = ground
	local function run(how) cv.kh2sora_feet = how; local p, low, top = sora(), 0, 0; for i = 1, 60 do low = draw(p, i * 4, 6.4 + i * 4 * 0.4, 1); top = math.max(top, low) end; cv.kh2sora_feet = 2 return top end
	check.near(run(3), run(1), 1e-6)
end)

check.run("not in the air, the water, on the skateboard, on something that moves, far away, switched off", function()
	ground = function(x) return x * 0.4, 0.93 end; tread = ground
	local p = sora(); draw(p, 0, 6.4, 60); p.floor = false; draw(p, 0, 6.4, 1); check.eq(p.sets > 0, true, "it fades"); check.eq(draw(p, 0, 30, 15), 0); check.eq(p.sets, 0)
	for _, pick in ipairs({ { mode = "board_roll" }, { mode = "none" }, { mode = "idle", swim = true }, { mode = "idle", engine = true } }) do p = sora(); p.pick = pick; check.eq(draw(p, 0, 6.4, 30), 0); check.eq(p.sets, 0) end
	local lift = { z = 0, IsWorld = function() return false end, GetClass = function() return "func_movelinear" end, GetPos = function(s) return V(0, 0, s.z) end }
	p = sora(); p.on = lift; draw(p, 0, 6.4, 60); check.eq(p.sets, 3, "one that stands still is ground")
	local low; for i = 1, 40 do lift.z = i; ground = function(x) return i + x * 0.4, 0.93 end; tread = ground; low = draw(p, 0, 6.4 + i, 1) end; check.near(low, 6.4, 0.05, "down onto it, no lag"); check.eq(p.sets, 0, "no feet")
	ground = function(x) return x * 0.4, 0.93 end; tread = ground
	p = sora(); check.eq(draw(p, 5000, 2006.4, 30), 0)
	for _, n in ipairs({ "kh2sora_feet", "kh2sora_feature_feet" }) do p = sora(); draw(p, 0, 6.4, 30); cv[n] = 0; check.eq(draw(p, 0, 6.4, 1), 0); check.eq(p.sets, 0); cv[n] = n == "kh2sora_feet" and 2 or 1 end
end)

check.run("what counts as ground: no fighters, weapons, ragdolls, loose props; but the one he stands on does", function()
	local p, crate = sora(), nil; ground = function() return 0, 1 end; tread = ground
	local function e(t) return { actor = t.actor, IsWeapon = function() return t.weapon end, IsRagdoll = function() return t.rag end, GetMoveType = function() return t.loose and 6 or 0 end, GetCollisionGroup = function() return 0 end, IsWorld = function() return false end, GetClass = function() return "prop_physics" end, GetPos = function() return V() end,
		BoundingRadius = function() return t.small and 6 or 30 end, GetVelocity = function() return { LengthSqr = function() return t.moving and 100 or 0 end } end } end
	crate = e({ loose = true, moving = true, small = true }); draw(p, 0, 0, 2)
	check.eq(env.filter(e({})), true); check.eq(env.filter(e({ loose = true })), true, "a crate that lies still: stairs are built of them")
	for _, t in ipairs({ { actor = true }, { weapon = true }, { rag = true }, { loose = true, moving = true }, { loose = true, small = true } }) do check.eq(env.filter(e(t)), false) end
	p.on = crate; draw(p, 0, 0, 2); check.eq(env.filter(crate), true)
end)

check.run("a player made small: his sole, too", function()
	local p = sora(); ground = function(x) return x * 0.4, 0.93 end; tread = ground
	local pose = p.pose; function p:pose() pose(self) for i = 0, 6 do for _, k in ipairs({ 1, 2, 3, 5, 6, 7, 9, 10, 11 }) do self.B[i][k] = self.B[i][k] / 2 end self.B[i][12] = self.at.z + (self.B[i][12] - self.at.z) / 2 end end
	draw(p, 0, 6.4, 60); check.near(p.B[3][12], 1.6 + 15 / 2.54 / 2, 0.02)
end)
