-- The tram of Twilight Town on both sides (rules: core/towntram.lua): where it stands while a player's command runs, who is taken along, who is put out of its way. Asleep until
-- a tram stands: no hook, nothing is read.
--   KH2Sora.TownTram = { Tram = core/towntram.lua, ents = { [tram] = true }, .. }
--     .add(e)                    it stands (every client, the server) ; one that is gone is forgotten by itself, and the hooks with the last one
--     .box(lo, hi) -> faces      its solid in the form of Town.triangles
--     .stretch(e) -> g, was      what the server said last, and before that
--     .pose(e, time, out) -> out its place in the area ; .put(e, time) stands it there, solid and all
--     .offer(ply, pos) -> kind, e, p     KH2's reaction command for who stands at pos (Vector) now: 1 "Jump", 2 "Jump on" (core/leap.lua) | nil
--   KH2Sora.TownTramLeap(ply, pos) -> input.leap for core/loco.lua | nil      he has pressed the reaction button (sh_move.lua): both sides reckon it for themselves in his command
-- One clock: everybody's CurTime(). In a player's own command that is the command's time, the same on his PC and on the server, so his PC foresees what the server does: before he
-- moves, the tram stands where it is at that time, and whoever stood on it is moved with it from where it was one command ago (KH2: EXE adds that to his step; he turns
-- with it, the camera does not). In the air nobody is taken along, as in KH2.
-- Whom it meets: KH2 stops before Sora (core/towntram.lua) and pushes him aside softly, a wall behind him wins (EXE). Here: out to the nearest side; if
-- there is no room for him the tram is not solid for him in that command, so it drives through him: nobody is crushed, nobody is stuck in it.
local Tram = include("kh2sora/core/towntram.lua")
assert(Tram, "kh2sora: core/towntram.lua did not load")
local Leap, M = include("kh2sora/core/leap.lua"), include("kh2sora/core/movemath.lua")
assert(Leap and M, "kh2sora: a core file of sh_towntram.lua did not load")
local HOOK = "kh2sora_towntram"
local NEAR = 400 -- u: farther from its place than any corner of it and a player
local T = { Tram = Tram, Leap = Leap, ents = {} }
KH2Sora.TownTram = T

function T.box(lo, hi)
	local function side(ax, ay, bx, by) return { "w", ax, ay, lo[3], bx, by, lo[3], bx, by, hi[3], ax, ay, hi[3] } end
	return { side(lo[1], lo[2], hi[1], lo[2]), side(hi[1], lo[2], hi[1], hi[2]), side(hi[1], hi[2], lo[1], hi[2]), side(lo[1], hi[2], lo[1], lo[2]),
		{ "g", lo[1], lo[2], hi[3], hi[1], lo[2], hi[3], hi[1], hi[2], hi[3], lo[1], hi[2], hi[3] },
		{ "w", lo[1], hi[2], lo[3], hi[1], hi[2], lo[3], hi[1], lo[2], lo[3], lo[1], lo[2], lo[3] } }
end

function T.stretch(e)
	local g, t0, v1 = e.g, e:GetT0(), e:GetV1()
	if not g or g.t0 ~= t0 or g.v1 ~= v1 then
		e.was, e.g, e.at = g, { t0 = t0, s0 = e:GetS0(), v0 = e:GetV0(), v1 = v1 }, nil
	end
	return e.g, e.was
end
function T.pose(e, time, out)
	local g, was = T.stretch(e)
	return Tram.pose(e.t, (Tram.at(e.t, g, time, was)), out)
end
local P = {}
function T.put(e, time)
	T.stretch(e)
	if e.at == time then return end
	e.at = time
	local p, o = T.pose(e, time, P), e:GetOrigin()
	e:SetPos(Vector(o.x + p[1], o.y + p[2], o.z + p[3]))
	e:SetAngles(Angle(0, p.yaw, 0))
end

-- ---------------------------------------------------------------- a player's command
local function walks(ply)
	local mt = ply:GetMoveType()
	return ply:Alive() and mt ~= MOVETYPE_NOCLIP and mt ~= MOVETYPE_OBSERVER and not ply:InVehicle() and ply:GetObserverMode() == OBS_MODE_NONE and not KH2Sora.TownPlain(ply)
end
-- to another place in the middle of what he does ; to(v) -> where that place of his goes. The mover's own places go along (sh_move.lua MoveBy), and its facing
local function shift(ply, mv, to, turn)
	mv:SetOrigin(to(mv:GetOrigin()))
	if not (KH2Sora.IsSora and KH2Sora.IsSora(ply) and ply.GetStepPos and ply:GetMode() ~= 0) then return end
	ply:SetDrawPos(to(ply:GetDrawPos()))
	ply:SetStepPos(to(ply:GetStepPos()))
	ply:SetStepPrev(to(ply:GetStepPrev()))
	if turn ~= 0 then
		ply:SetYaw((ply:GetYaw() + turn + 180) % 360 - 180)
		ply:SetYawPrev((ply:GetYawPrev() + turn + 180) % 360 - 180)
	end
	if SERVER then KH2Sora.PushWay(ply) end
end
local A, B, soft = {}, {}, nil
local function meet(ply, mv, e, now)
	T.put(e, now)
	local o, p = e:GetOrigin(), T.pose(e, now, B)
	local at = mv:GetOrigin()
	if (at.x - o.x - p[1]) ^ 2 + (at.y - o.y - p[2]) ^ 2 > NEAR * NEAR then return end
	local mins, maxs = ply:GetHull()
	if ply:Crouching() then mins, maxs = ply:GetHullDuck() end
	if ply:GetGroundEntity() == e then
		local a = T.pose(e, now - engine.TickInterval(), A)
		local function to(v)
			local x, y, z = Tram.carry(a, p, v.x - o.x, v.y - o.y, v.z - o.z)
			return Vector(o.x + x, o.y + y, o.z + z)
		end
		local _, _, _, turn = Tram.carry(a, p, 0, 0, 0)
		-- a bridge over the way is lower than he is tall: there he stays and it drives on under him (KH2: the way it takes him goes through the walls' test with his own)
		local goal = to(at)
		-- (without the tram itself: where its way climbs, its roof is over his feet by now)
		local tr = KH2Sora.MapHull({ start = at, endpos = goal, mins = mins, maxs = maxs, filter = ply, but = e }, ply)
		if tr.StartSolid then return end
		local less = tr.Hit and tr.HitPos - goal
		shift(ply, mv, less and function(v) return to(v) + less end or to, turn)
		return
	end
	local dx, dy = Tram.out(e.t, p, at.x - o.x, at.y - o.y, at.z - o.z, maxs.x, maxs.z)
	if not dx then return end
	local by = Vector(dx, dy, 0)
	local tr = util.TraceHull({ start = at, endpos = at + by, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = { ply, e } })
	if tr.StartSolid or tr.Hit then
		soft = e
		e:SetNotSolid(true)
		if tr.StartSolid then return end
		by = tr.HitPos - at
	end
	shift(ply, mv, function(v) return v + by end, 0)
end

-- ---------------------------------------------------------------- onto it
local Q = {}
function T.offer(ply, pos)
	if next(T.ents) == nil or KH2Sora.TownPlain(ply) then return nil end
	local now = CurTime()
	for e in pairs(T.ents) do
		if IsValid(e) and e.built then
			if e.leaps == nil then e.leaps = Leap.check(e.t) end -- (a build without: nothing)
			local o = e:GetOrigin()
			local p = e.leaps and T.pose(e, now, Q)
			if p and (pos.x - o.x - p[1]) ^ 2 + (pos.y - o.y - p[2]) ^ 2 < NEAR * NEAR then
				local kind = Leap.offer(e.t, p, pos.x - o.x, pos.y - o.y, pos.z - o.z)
				if kind then return kind, e, p end
			end
		end
	end
end
function KH2Sora.TownTramLeap(ply, pos)
	local kind, e, p = T.offer(ply, pos)
	if not kind then return nil end
	local o = e:GetOrigin()
	local g = Leap.go(e.t, p, T.pose(e, CurTime() - 1 / 60, {}), pos.x - o.x, pos.y - o.y, kind)
	local way = M.from_gmod(g.x, g.y, 0)
	local d = math.sqrt(way.x * way.x + way.z * way.z)
	local cv = SERVER and GetConVar("kh2sora_debug_move")
	if cv and cv:GetBool() then KH2Sora.Log("TOWN leap ply=%d kind=%d speed=%.1f", ply:EntIndex(), kind, g.speed) end
	return { kind = kind, x = way.x / d, z = way.z / d, speed = g.speed }
end

local on = false
local function hooks(want)
	if on == want then return end
	on = want
	if not want then
		hook.Remove("SetupMove", HOOK)
		hook.Remove("FinishMove", HOOK)
		return
	end
	hook.Add("SetupMove", HOOK, function(ply, mv)
		if not walks(ply) then return end
		local now = CurTime()
		if KH2Sora.TownTramClock then KH2Sora.TownTramClock(ply, now) end -- (cl_towntram.lua)
		for e in pairs(T.ents) do
			if not IsValid(e) then T.ents[e] = nil if next(T.ents) == nil then hooks(false) end
			elseif e.built then meet(ply, mv, e, now) end
		end
	end)
	hook.Add("FinishMove", HOOK, function()
		if not soft then return end
		if IsValid(soft) then soft:SetNotSolid(false) end
		soft = nil
	end)
end
function T.add(e)
	T.ents[e] = true
	hooks(true)
end
function T.none() -- (sv_towntram.lua: the town goes)
	T.ents = {}
	hooks(false)
end
