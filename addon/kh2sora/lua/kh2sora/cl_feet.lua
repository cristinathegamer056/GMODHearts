-- His feet on stairs and slopes on this screen (rules, KH2's and ours: core/feet.lua; docs D-FEET-1): every Sora and Roxas, in every form and costume. A picture only: nothing of it
-- goes into his movement, his hits or to the server.
--   KH2Sora.FeetFloor(ply, pick, at) -> u    sh_anim.lua, once a frame: how much lower he is drawn (at = where the box has him, his drawn place); the camera follows that place
--   KH2Sora.FeetBody(ent, ply)               ent is a body that plays ply's motions (his Drive Form's: cl_parts.lua); his own is taken care of here
-- The legs are bent as the engine has just worked out his bones ("BuildBonePositions"), so all that hangs on him goes with them: clothes, shadow, reflection.
-- Not in the air, the water, on a ladder, in a seat, on the skateboard, in a boss's hold (all of these: another draw, or not on the ground). On something that moves: down onto it, no
-- feet (his drawn place and its place are a moment apart: they would tremble).
-- Setting (this client's, saved): kh2sora_feet 1 = as KH2, only softer (ours): a foot takes a step in about three pictures, the tip of his shoe counts as well as the ankle,
--   and the shoe lies on a slope | 2 = exactly KH2 | 3 = 1, and standing still both feet on the ground (he goes down as far as the lower one needs) | 0 = off. kh2sora_feature_feet 0 (server): nobody
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Feet, Board, Actor = include("kh2sora/core/feet.lua"), include("kh2sora/core/board.lua"), include("kh2sora/core/actor.lua")
assert(Feet and Board and Actor, "kh2sora: a core file of cl_feet.lua did not load")

local cvHow = CreateClientConVar("kh2sora_feet", "1", true, false, "on stairs and slopes, only on your screen: 1 = the higher foot is raised, softly, the whole shoe on the ground, 2 = exactly as in Kingdom Hearts II, 3 = 1, and both feet on the ground when he stands still, 0 = off", 0, 3)
local cvOn = nil

local FAR = 2000 * 2000   -- u from the main view (EyePos is that of whatever was drawn last: a mirror, a sky): farther than this nobody sees it
local FADE = 10           -- 1/s
local BELOW = 12          -- u under a sole the ground is still known (for the softness, and for both feet on the ground)
local DROP = 14           -- u: the farthest he goes down for his lower foot
local WALKS = 8           -- u/s: slower is standing
local STEP = 18           -- u over what carries him: higher he cannot step (Garry's Mod's own), nor does a foot (a low wall beside him)
local SLOPE = 0.7         -- a floor's normal: steeper is a wall
local SAME = 0.3          -- u: a foot that has moved less in the same picture is not asked for again (shadow, mirror, picture)

local state = setmetatable({}, { __mode = "k" }) -- player -> { st, w (feet), frame, x, y, z (his drawn place), ge, gx, gy, gz, still, drop, foot = { { frame, x, y, g } .. } }
local owner = setmetatable({}, { __mode = "k" }) -- body -> player
local calls = setmetatable({}, { __mode = "k" }) -- body -> its callback's id
local rigs = {} -- model -> Feet.rig | false

-- ---- lines: one table each, nothing made anew
local carrier = NULL -- what he stands on: it always counts
local SMALL, CALM = 10, 4 -- of the crates and other loose things the large ones that lie still (stairs built of them): u, (u/s) squared
local function meets(e)
	if e == carrier then return true end
	if Actor.is(e) or e:IsWeapon() or e:IsRagdoll() or KH2Sora.NoTouch and KH2Sora.NoTouch(e:GetCollisionGroup()) then return false end
	return e:GetMoveType() ~= MOVETYPE_VPHYSICS or e:BoundingRadius() > SMALL and e:GetVelocity():LengthSqr() < CALM
end
local ask = { start = Vector(), endpos = Vector(), mask = MASK_SOLID, filter = meets, output = {} }
local busy = 0 -- the picture in which a line is on its way (one within another, on this one table, ended in the town's filter calling itself: seen on a second client)
local function line(ply, x, y, top, bottom, town)
	if busy == FrameNumber() then return nil end
	busy = FrameNumber()
	ask.filter = meets
	ask.start:SetUnpacked(x, y, top)
	ask.endpos:SetUnpacked(x, y, bottom)
	ask.town = town
	local tr = KH2Sora.MapLine(ask, ply)
	busy = 0
	if not tr or not tr.Hit or tr.StartSolid then return nil end
	return tr.HitPos.z, tr.HitNormal.z
end
local function floor(ply, x, y, top, bottom) return line(ply, x, y, top, bottom, nil) end
-- KH2's treads lie among its walls for attacks: his body goes up a smooth ramp there (DATA map flags: step, for feet)
local function tread(ply, x, y, top, bottom) return line(ply, x, y, top, bottom, "attack") end

-- What carries him. The engine tells only the player himself (seen on a second client, 2026-12-26: another one stands on "the world", on a crate and a lift, too): for the others his
-- box is let down onto it, ten times a second
local hull = { start = Vector(), endpos = Vector(), mins = Vector(-15, -15, 0), maxs = Vector(15, 15, 1), mask = MASK_PLAYERSOLID, output = {} }
local function under(ply, s, at)
	if ply == LocalPlayer() then return ply:GetGroundEntity() end
	if s.asked and s.frame - s.asked < 6 and s.asked <= s.frame and (s.found == NULL or IsValid(s.found)) then return s.found end
	hull.start:SetUnpacked(at.x, at.y, at.z + 2)
	hull.endpos:SetUnpacked(at.x, at.y, at.z - 4)
	hull.filter = ply
	local e = util.TraceHull(hull).Entity
	s.asked, s.found = s.frame, IsValid(e) and e or NULL
	return s.found
end

local function on(ply, pick)
	return ply:OnGround() and ply:Alive() and pick.mode ~= "none" and not pick.engine and not pick.swim and not Board.is(pick.mode)
end

function KH2Sora.FeetFloor(ply, pick, at)
	cvOn = cvOn or GetConVar("kh2sora_feature_feet")
	local how = cvOn and cvOn:GetBool() and cvHow:GetInt() or 0
	local s = state[ply]
	if how == 0 or at:DistToSqr(MainEyePos()) > FAR then
		if s then state[ply] = nil end
		return 0
	end
	local now = on(ply, pick)
	if not s then
		if not now then return 0 end
		s = { st = Feet.new(), w = 0, drop = 0, foot = {} }
		state[ply] = s
		KH2Sora.FeetBody(ply, ply)
	end
	local frame = FrameNumber()
	if s.frame == frame then return s.low end
	if s.frame and frame - s.frame > 30 then s.st, s.w, s.drop = Feet.new(), 0, 0 end -- (not drawn meanwhile, or held)
	s.frame = frame
	local dt = math.min(FrameTime(), 0.1)
	-- what carries him: does it move
	local ge = now and under(ply, s, at) or NULL
	carrier = ge
	local moves = false
	if IsValid(ge) and not ge:IsWorld() then
		local p = ge:GetPos()
		moves = s.ge == ge and math.abs(p.x - s.gx) + math.abs(p.y - s.gy) + math.abs(p.z - s.gz) > 0.01
		s.ge, s.gx, s.gy, s.gz = ge, p.x, p.y, p.z
	else
		s.ge = nil
	end
	s.still = moves and 0.3 or math.max((s.still or 0) - dt, 0)
	if s.still > 0 then s.st.want = nil end -- (its own way up and down is no step)
	s.low = Feet.down(s.st, at.x, at.y, at.z, floor, ply, dt, now)
	s.w = math.max(0, math.min(1, s.w + (now and s.still <= 0 and FADE or -FADE) * dt))
	-- both feet on the ground: as low as the lower one needs it
	-- only as he stands: in a run it pressed him down by up to 20 u and up again (measured on the town's stairs)
	local stands = how == 3 and now and s.x and math.abs(at.x - s.x) + math.abs(at.y - s.y) <= WALKS * dt
	s.stands = stands and (s.stands or 0) + dt or 0
	local plant = s.stands > 0.1 and 1 or 0
	s.plant = (s.plant or 0) + (plant - (s.plant or 0)) * (1 - math.exp(-14 * dt))
	if s.plant < 0.01 then s.plant = 0 end
	local want = plant == 1 and s.w > 0 and s.under and math.min(s.under, DROP) or 0
	s.drop = s.drop + (want * s.w - s.drop) * (1 - math.exp(-14 * dt))
	if s.drop < 0.01 then s.drop = 0 end
	s.low = s.low + s.drop
	s.top = at.z + STEP
	s.x, s.y, s.z, s.how, s.dt, s.soft, s.under = at.x, at.y, at.z - s.low, how, dt, how ~= 2, nil
	s.anti = pick.form == 6
	s.town = IsValid(ge) and ge:GetClass() == "kh2sora_town"
	if not now and s.w <= 0 and s.low <= 0 then state[ply] = nil end
	return s.low
end

local function rigOf(ent)
	local model = ent:GetModel() or ""
	local r = rigs[model]
	if r == nil then
		r = Feet.rig(ent:GetBoneCount(), function(i) return ent:GetBoneName(i) end, function(i) return ent:GetBoneParent(i) end) or false
		rigs[model] = r
		if not r then KH2Sora.Log("FEET not his skeleton: %s", model) end
	end
	return r
end

local B, M = {}, {} -- a bone's twelve numbers, its matrix (one body at a time)
local function read(ent, i)
	local m = ent:GetBoneMatrix(i)
	M[i] = m
	if not m then return false end
	local b = B[i]
	if not b then b = {} B[i] = b end
	b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12] = m:Unpack()
	return true
end
local function rest(ent, leg, list)
	for k = 1, #list do
		local i = list[k]
		if i ~= leg.hip and i ~= leg.knee and i ~= leg.ankle and not read(ent, i) then return false end
	end
	return true
end
local function put(ent, list)
	for k = 1, #list do
		local i = list[k]
		local m, b = M[i], B[i]
		m:SetUnpacked(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], 0, 0, 0, 1)
		ent:SetBoneMatrix(i, m)
	end
end

local function foot(ent, ply, s, leg, i)
	if not (read(ent, leg.hip) and read(ent, leg.knee) and read(ent, leg.ankle)) then return end
	local h, a = B[leg.hip], B[leg.ankle]
	local size = math.sqrt(h[1] * h[1] + h[5] * h[5] + h[9] * h[9]) -- (SetModelScale is in every bone)
	local sole, reach = leg.sole * size, Feet.reach(B, leg)
	local f = s.foot[i]
	if not f then f = {} s.foot[i] = f end
	if f.frame ~= s.frame or math.abs(f.x - a[4]) + math.abs(f.y - a[8]) > SAME then
		local top, bottom = math.min(a[12] + reach + sole, s.top), a[12] - sole - BELOW
		local g, nz, lean = nil, nil, 0
		if top > bottom then g, nz = tread(ply, a[4], a[8], top, bottom) end
		-- ours: KH2 looks under the ankle alone, and the tip of his shoe is in the next step (a map's are higher than its own). Steps only: not on a slope
		if leg.toes and s.soft and top > bottom and read(ent, leg.toes) then
			local t = B[leg.toes]
			local dx, dy = (t[4] - a[4]) * Feet.TIP, (t[8] - a[8]) * Feet.TIP
			local g2, n2 = tread(ply, a[4] + dx, a[8] + dy, top, bottom)
			if g2 and n2 > 0.999 and g2 > (g or bottom) then
				g = g2
			elseif g and g2 and nz < 0.999 and n2 < 0.999 and nz > SLOPE and n2 > SLOPE and not s.town and dx * dx + dy * dy > 4 then
				lean = (g2 - g) / math.sqrt(dx * dx + dy * dy) -- a slope: his shoe lies on it (in the town that would be the ramp hidden in the stairs)
			end
		end
		if f.frame ~= s.frame then -- (once a picture; the ground against his own height: a slope he walks up is no step)
			g = Feet.soft(s.st, i, (g or s.z - BELOW) - s.z, s.dt, s.soft and f.frame == s.frame - 1) + s.z
		end
		if f.frame ~= s.frame then f.t = leg.toes and Feet.lean(s.st, i, lean, s.dt) or 0 end
		f.frame, f.x, f.y, f.g = s.frame, a[4], a[8], g
	end
	local u = Feet.raise(a[12], f.g, sole, reach)
	if s.how == 3 then
		local flat = f.g and f.g - s.z or 0
		if flat > reach + sole then flat = 0 end
		s.under = math.max(s.under or 0, -flat + s.drop)
		u = u + (math.max(flat, -BELOW) - u) * s.plant
	end
	u = u * s.w
	local t = f.t * s.w
	if math.abs(u) < 0.05 and math.abs(t) < 0.01 then return end
	if not (rest(ent, leg, leg.up) and rest(ent, leg, leg.mid) and rest(ent, leg, leg.low)) then return end -- (the engine did not work out all of him this time)
	if math.abs(u) >= 0.05 then
		Feet.lift(B, leg, u)
		put(ent, leg.up) put(ent, leg.mid)
	end
	if t ~= 0 then Feet.tilt(B, leg, t) end
	put(ent, leg.low)
end

local function build(ent)
	local ply = owner[ent]
	local s = ply and state[ply]
	if not s or s.w <= 0 or s.frame ~= FrameNumber() or busy == s.frame then return end -- (busy: the engine works him out in the middle of a line, not to draw him)
	local p = ent:GetPos()
	if math.abs(p.x - s.x) + math.abs(p.y - s.y) + math.abs(p.z - s.z) > 0.5 then return end -- (the engine asks for him where it has him, too: that is not drawn)
	local rig = rigOf(ent)
	if not rig then return end
	carrier = s.ge or NULL
	for i = 1, #rig.legs do foot(ent, ply, s, rig.legs[i], i) end
	if s.anti then for i = 1, #rig.hands do foot(ent, ply, s, rig.hands[i], 2 + i) end end
end
function KH2Sora.FeetBody(ent, ply)
	if owner[ent] == nil then calls[ent] = ent:AddCallback("BuildBonePositions", build) end
	owner[ent] = ply
end
-- A full network update (a hitch, lag, a far jump) makes the player anew on this screen, without the callback, and he is still the same key here: seen live, his feet had stopped
hook.Add("EntityRemoved", "kh2sora_feet", function(ent)
	if calls[ent] then ent:RemoveCallback("BuildBonePositions", calls[ent]) end -- (should it outlive the update: never two)
	owner[ent], state[ent], calls[ent] = nil, nil, nil
end)
