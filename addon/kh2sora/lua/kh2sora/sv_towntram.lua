-- The tram of Twilight Town, server (rules: core/towntram.lua; both sides: sh_towntram.lua): makes it where an area's table has one, says when it stops, goes and hurries, and takes
-- things and NPCs along that stand on it. In an area without a tram, so in the Sandlot, nothing of this runs.
--   KH2Sora.TownTramKeep(u)        sv_town.lua restore(), for each area that stands (its `up`): there is a tram, again too after "Clean up everything"
--   KH2Sora.TownTramDown()         the town goes
-- Sent: only a new stretch (four numbers) when it stops, goes or changes its speed; LEAD before it counts, so that it is on the PCs in time.
-- Log: "TOWN tram key= way= u", "TOWN no tram key=: why", kh2sora_debug_move 1: "TOWN tram stop|go|fast|slow s="
local T, Tram, Actor = KH2Sora.TownTram, KH2Sora.TownTram.Tram, include("kh2sora/core/actor.lua")
assert(Actor, "kh2sora: core/actor.lua did not load")
local CLASS, HOOK = "kh2sora_towntram", "kh2sora_towntram_sv"
local LEAD = 0.2 -- s (ours, D-TOWN-20): longer than the way to the server and back of nearly everybody. Alone on one's own PC: none, as KH2
local PILE = 200 -- u over its roof: so high may things stand on each other
local STILL = 60 -- u/s up or down: what flies by over its roof is not taken along
local SLIM = 3 -- u off each side of a thing's box, so that what only touches does not count
local AWAY = 60 -- u/s: a thing in its way is thrown aside a little faster than it comes
local trams = {} -- [area's row] = { e, u, brain, ride = { [ply] = true } , last = pose }

local function plain(ply) return KH2Sora.TownPlain(ply) end
local function lead() return game.SinglePlayer() and 0 or LEAD end
local function say(e, g)
	e:SetT0(g.t0) e:SetS0(g.s0) e:SetV0(g.v0) e:SetV1(g.v1)
	local cv = GetConVar("kh2sora_debug_move")
	if cv and cv:GetBool() then KH2Sora.Log("TOWN tram %s s=%.0f", g.v1 == 0 and "stop" or g.v0 == 0 and "go" or g.v1 > g.v0 and "fast" or "slow", g.s0) end
end

-- what KH2's script asks for: who is there, whether somebody rides, whether anybody sees it
local function sees(d, p, here)
	local o = d.e:GetOrigin()
	local out = { people = {}, others = {}, ridden = false, unseen = true }
	local ride = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply:Alive() and not plain(ply) then
			local at, mt = ply:GetPos(), ply:GetMoveType()
			local free = mt == MOVETYPE_NOCLIP and not ply:InVehicle() or ply:GetObserverMode() ~= OBS_MODE_NONE
			if ply:GetGroundEntity() == d.e then ride[ply], out.ridden = true, true end
			if not free then out.people[#out.people + 1] = { at.x - o.x, at.y - o.y, at.z - o.z, left = d.ride[ply] and not ride[ply] } end
			if out.unseen and here[ply] then
				local e, f = ply:EyePos(), ply:EyeAngles():Forward()
				if Tram.seen(p, e.x - o.x, e.y - o.y, e.z - o.z, f.x, f.y, f.z) then out.unseen = false end
			end
		end
	end
	d.ride = ride
	return out
end

local LO, HI = Vector(0, 0, 0), Vector(0, 0, 0)
local function around(d, p) -- everything near it that is no player
	local o, far = d.e:GetOrigin(), 260
	LO.x, LO.y, LO.z = o.x + p[1] - far, o.y + p[2] - far, o.z + p[3] - 20
	HI.x, HI.y, HI.z = o.x + p[1] + far, o.y + p[2] + far, o.z + p[3] + d.e.t.hi[3] + PILE
	local actors, things = {}, {}
	for _, x in ipairs(ents.FindInBox(LO, HI)) do
		if IsValid(x) and not x:IsPlayer() and not x.kh2sora_townground and not IsValid(x:GetParent()) then
			if Actor.is(x) then actors[#actors + 1] = x
			elseif x:GetMoveType() == MOVETYPE_VPHYSICS and x:IsSolid() then things[#things + 1] = x end
		end
	end
	return actors, things
end
local function moves(x) -- a thing nobody holds, that is not frozen
	local ph = x:GetPhysicsObject()
	return IsValid(ph) and ph:IsMotionEnabled() and not x:IsPlayerHolding() and ph
end

-- from the pose a (a tick ago) to p
local function take(d, a, p, actors, things)
	local t, o = d.e.t, d.e:GetOrigin()
	local function to(v)
		local x, y, z, turn = Tram.carry(a, p, v.x - o.x, v.y - o.y, v.z - o.z)
		return Vector(o.x + x, o.y + y, o.z + z), turn
	end
	for _, x in ipairs(actors) do
		local at = x:GetPos()
		if Tram.above(t, a, at.x - o.x, at.y - o.y, at.z - o.z, 4) then
			local v, turn = to(at)
			local lo, hi = x:WorldSpaceAABB()
			local tr = KH2Sora.MapHull({ start = at, endpos = v, mins = lo - at + Vector(0, 0, 1), maxs = hi - at, filter = x, but = d.e })
			if not tr.Hit and not tr.StartSolid then
				x:SetPos(v)
				local ang = x:GetAngles()
				ang.y = ang.y + turn
				x:SetAngles(ang)
			end
		else
			local lo, hi = x:WorldSpaceAABB()
			local dx, dy = Tram.out(t, p, at.x - o.x, at.y - o.y, at.z - o.z, (hi.x - lo.x) / 2, hi.z - lo.z)
			if dx then
				local by = at + Vector(dx, dy, 0)
				local tr = util.TraceHull({ start = at, endpos = by, mins = lo - at, maxs = hi - at, mask = MASK_NPCSOLID, filter = { x, d.e } })
				if not tr.StartSolid and not tr.Hit then x:SetPos(by) end -- (no room: it drives through him)
			end
		end
	end
	for _, x in ipairs(things) do
		local ph = moves(x)
		if ph then
			local lo, hi = x:WorldSpaceAABB()
			local mx, my = (lo.x + hi.x) / 2 - o.x, (lo.y + hi.y) / 2 - o.y
			if Tram.above(t, a, mx, my, lo.z - o.z, PILE) then
				local mid = Vector(mx + o.x, my + o.y, (lo.z + hi.z) / 2)
				local in_ = Vector(math.max((hi.x - lo.x) / 2 - SLIM, 1), math.max((hi.y - lo.y) / 2 - SLIM, 1), math.max((hi.z - lo.z) / 2 - SLIM, 1))
				local tr = KH2Sora.MapHull({ start = mid, endpos = (to(mid)), mins = in_ * -1, maxs = in_, filter = x, but = d.e }) -- (a bridge over the way: what is too tall stays)
				if math.abs(ph:GetVelocity().z) < STILL and not tr.Hit and not tr.StartSolid then
					for i = 0, x:GetPhysicsObjectCount() - 1 do
						local q = x:GetPhysicsObjectNum(i)
						if IsValid(q) then
							local v, turn = to(q:GetPos())
							local ang = q:GetAngles()
							ang:RotateAroundAxis(Vector(0, 0, 1), turn)
							q:SetPos(v)
							q:SetAngles(ang)
						end
					end
				end
			else
				local dx, dy = Tram.out(t, p, mx, my, lo.z - o.z, math.min(hi.x - lo.x, hi.y - lo.y) / 2, hi.z - lo.z)
				if dx then
					local n, tick = math.max(math.sqrt(dx * dx + dy * dy), 1e-6), engine.TickInterval()
					local vx, vy, v = (p[1] - a[1]) / tick, (p[2] - a[2]) / tick, ph:GetVelocity()
					ph:Wake()
					ph:SetVelocity(Vector(vx + dx / n * AWAY, vy + dy / n * AWAY, v.z))
				end
			end
		end
	end
end

local function visitors(u) -- who is in its area | nil
	local here
	for _, ply in ipairs(player.GetAll()) do
		if not plain(ply) and (not KH2Sora.TownMore or KH2Sora.TownMore.of(ply) == u) then
			here = here or {}
			here[ply] = true
		end
	end
	return here
end
local function run(d, now)
	local e = d.e
	T.put(e, now)
	local p, here = T.pose(e, now, d.spare or {}), visitors(d.u)
	local g = T.stretch(e)
	if not here and not d.brain.waits and g.t0 <= now then -- nobody is there: it drives on by the clock and looks for nothing (what stood on it stays behind)
		d.spare, d.last, d.near, d.look = p, nil, nil, nil
		if next(d.ride) then d.ride = {} end
		return
	end
	if d.last and (p[1] ~= d.last[1] or p[2] ~= d.last[2]) then take(d, d.last, p, around(d, p)) end
	d.spare, d.last = d.last, p
	if d.look == nil or now >= d.look then -- (NPCs before it: ten times a second is enough for a walk)
		d.look, d.near = now + 0.1, (around(d, p))
	end
	local others, o = {}, e:GetOrigin()
	for _, x in ipairs(d.near) do
		if IsValid(x) and (not x.Health or x:Health() > 0) then
			local at = x:GetPos()
			others[#others + 1] = { at.x - o.x, at.y - o.y, at.z - o.z }
		end
	end
	local s = sees(d, p, here or {})
	s.others = others
	local new = Tram.think(e.t, d.brain, g, now, lead(), s)
	if new then say(e, new) end
end
local function tick()
	local now = CurTime()
	for _, d in pairs(trams) do
		local e = d.e
		if IsValid(e) and e.built then run(d, now)
		elseif IsValid(e) and not e.built and CurTime() >= (e.again or 0) then e:Build() end
	end
end
-- What the engine tells the clients of its place is that of the area's middle, always: nothing to send (the same as the last time). The next Tick puts it back; no physics runs in between
local function home()
	for _, d in pairs(trams) do
		local e = d.e
		if IsValid(e) and e.at then
			e.at = nil
			e:SetPos(e:GetOrigin())
			e:SetAngles(Angle(0, 0, 0))
		end
	end
end

local function make(u, t)
	local e = ents.Create(CLASS)
	if not IsValid(e) then return end
	e:SetPos(u.base)
	e:SetArea(u.area) e:SetKey(u.key) e:SetHash(u.hash) e:SetOrigin(u.base)
	e:SetT0(CurTime()) e:SetS0(0) e:SetV0(Tram.SLOW) e:SetV1(Tram.SLOW)
	e:Spawn()
	trams[u.area] = { e = e, u = u, brain = Tram.brain(), ride = {} }
	KH2Sora.Log("TOWN tram key=%s way=%.0f u", u.key, #t.way / 4 * t.step)
	hook.Add("Tick", HOOK, tick)
	hook.Add("SetupPlayerVisibility", HOOK, home)
end

function KH2Sora.TownTramKeep(u)
	if u.tram == nil or u.tramOf ~= u.key then -- (asked once for each ground)
		u.tramOf = u.key
		local t = KH2Sora.TownTable(u.key)
		u.tram = t and t.tram or false
		local ok, why = true, nil
		if u.tram then ok, why = Tram.check(u.tram) end
		if not ok then
			u.tram = false
			KH2Sora.Log("TOWN no tram key=%s: the table is damaged (%s). Run Setup again", u.key, why)
		end
		local d = trams[u.area]
		if d and d.e:IsValid() and not u.tram then d.e:Remove() end
	end
	if not u.tram then return end
	local d = trams[u.area]
	if not (d and IsValid(d.e) and not d.e:IsMarkedForDeletion() and d.u == u) then
		if d and IsValid(d.e) then d.e:Remove() end
		make(u, u.tram)
	end
end

function KH2Sora.TownTramDown()
	if next(trams) == nil then return end
	hook.Remove("Tick", HOOK)
	hook.Remove("SetupPlayerVisibility", HOOK)
	for _, d in pairs(trams) do if IsValid(d.e) then d.e:Remove() end end
	trams = {}
	T.none()
end
