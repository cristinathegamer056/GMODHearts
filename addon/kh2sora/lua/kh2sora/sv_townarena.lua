-- The hidden arena of Twilight Town, server (decided, 2026-12-25; D-TOWN-24; rules: core/townarena.lua): a boss called where there is no room for his ring takes his fighters onto a floor
-- high over the town, through KH2's own dark (sv_townload.lua TownFade), and afterwards each one home to where he was. sv_boss.lua asks only after its own ring search has failed.
-- On every other map, and while nobody is up there, no hook of this file is there.
--   KH2Sora.TownArenaOn(up | nil, tools)     sv_town.lua, when the town stands / goes. tools = its own functions
--   KH2Sora.TownArenaCan() -> bool           the town stands on its own map
--   KH2Sora.TownArenaNear(ply, p, r) -> bool     would p be in a fight of ply's here (r = the ring's radius). Who flies with noclip or sits in a vehicle is busy: only his own call takes him (coordinator)
--   KH2Sora.TownArenaLife(ply) -> bool       his new life began: he is home (sv_town.lua PlayerSpawn)
--   KH2Sora.TownArenaGo(list, r, go) -> true | false, line     takes them there, the first one stands before the boss. When all have arrived: go(ring, that one); nobody came, or no ring: go(nil)
--   KH2Sora.TownArenaLeave(ply, still, out, over) -> bool     he leaves the fight up there by his own word (sv_bossleave.lua): dark, out(ply), home, light, over(ply). still(ply): he is in that fight yet.
--                                            false: he is not one of those who were taken up
-- homes[ply] = { at, yaw, n = row of Town.AREAS, loose = he did not stand there: the nearest place, on, foot = the thing he stood on and where it was, plain, up = he has been moved up, new = a new life has begun, back = on his way home }: kept until he is home again,
-- so that nobody stays up there, whatever ended his fight. Who leaves the server is remembered Hidden.STAY s by his Steam account.
-- Log: "TOWN arena up n= r=", "TOWN arena ply= at= home= area=", "TOWN arena home ply= at= why=fight|quit|life|here|rejoin", "TOWN arena away ply=", "TOWN arena closed things="
if not SERVER then return end
local Town, Load, Hidden = KH2Sora.Town, KH2Sora.TownLoad, KH2Sora.TownArena
local Ring, Finish, Actor = include("kh2sora/core/ring.lua"), include("kh2sora/core/bossfinish.lua"), include("kh2sora/core/actor.lua")
assert(Ring and Finish and Actor, "kh2sora: a core file of sv_townarena.lua did not load")
local HOOK, CLASS = "kh2sora_townarena", "kh2sora_townarena"
local ROW = 48 -- u between two on the map's plain floor

local K, up = nil, nil -- sv_town.lua's functions, its `up`
local A = nil -- it stands: { r, was = what was in the air there before, who = the fighters, trod = who has stood on the floor, ring = nil: not looked for yet, false: none, trip = { list, go } | nil }
local homes, left = {}, {} -- ply -> .. ; [SteamID64] = { h, t }
local begin, stop

function KH2Sora.TownArenaOn(u, tools) up, K = u, tools or K end
function KH2Sora.TownArenaCan() return up ~= nil end
function KH2Sora.TownArenaNear(ply, p, r)
	if p == ply then return true end
	if KH2Sora.TownPassing(p) and not (homes[p] and homes[p].back) or not K.walks(p) or p:InVehicle() or KH2Sora.TownApart(ply, p) then return false end
	local a, b = ply:GetPos(), p:GetPos()
	return Hidden.near(r, b.x - a.x, b.y - a.y, b.z - a.z, Ring.BAND)
end

-- ---------------------------------------------------------------- the floor
local function floor() -- there, also after "Clean up everything"
	local e = KH2Sora.TownArenaFloor()
	if e then return e end
	e = ents.Create(CLASS)
	if not IsValid(e) then return nil end
	e.kh2sora_setup = true
	e:SetPos(Vector(0, 0, Hidden.TOP))
	e:Spawn()
	return e
end
local function things()
	local far = Hidden.HALF + Hidden.SIDE
	return ents.FindInBox(Vector(-far, -far, Hidden.LOW), Vector(far, far, Hidden.CEIL))
end
-- The air up there is everybody's: a plane, a builder's house stay. Away goes only what would rain onto the town without the floor: what lies on it, and what the fighters have made up there.
-- Never what is frozen, or tied to something frozen, nor a vehicle somebody sits in
local ORB = "kh2sora_driveorb"
local function seats() -- -> the vehicles somebody sits in, and what they hang on
	local out = {}
	for _, p in ipairs(player.GetAll()) do
		local v = p:InVehicle() and p.GetVehicle and p:GetVehicle() or nil
		while v and IsValid(v) and not out[v] do out[v], v = true, v:GetParent() end
	end
	return out
end
local function holds(e, sat)
	local all = constraint.GetAllConstrainedEntities(e) or {}
	all[e] = e
	for _, x in pairs(all) do
		if IsValid(x) then
			local ph = x:GetMoveType() == MOVETYPE_VPHYSICS and x:GetPhysicsObject()
			if sat[x] or ph and IsValid(ph) and not ph:IsMotionEnabled() then return true end
		end
	end
	return false
end
local function close()
	local n, sat = 0, seats()
	for _, e in ipairs(things()) do
		if IsValid(e) and not A.was[e] and not e:IsPlayer() and e:GetClass() ~= CLASS and not IsValid(e:GetParent()) and not (e.IsWeapon and e:IsWeapon() and IsValid(e:GetOwner())) then
			local go = e:GetClass() == ORB
			if not go and (e:GetMoveType() == MOVETYPE_VPHYSICS or Actor.is(e)) then
				go = (Hidden.lies(e:WorldSpaceAABB().z) or e.GetCreator ~= nil and A.who[e:GetCreator()] == true) and not holds(e, sat)
			end
			if go then
				e:Remove()
				n = n + 1
			end
		end
	end
	local e = KH2Sora.TownArenaFloor()
	if e then e:Remove() end
	A = nil
	KH2Sora.Log("TOWN arena closed things=%d", n)
end

-- ---------------------------------------------------------------- places
local function homeOf(p) -- where he comes back to
	local g = p:OnGround() and p:GetGroundEntity() or nil
	local h = { at = p:GetPos(), yaw = p:EyeAngles().y, plain = KH2Sora.TownPlain(p) }
	local u = KH2Sora.TownMore and KH2Sora.TownMore.of(p) or up
	if g and g ~= KH2Sora.TownArenaFloor() and not KH2Sora.IsTownGround(g) and g:GetMoveType() == MOVETYPE_VPHYSICS then h.on, h.foot = g, g:GetPos() end -- (something built, high over the town perhaps)
	if g == KH2Sora.TownArenaFloor() and g or not (g and K.walks(p) and not p:InVehicle() and not g.kh2sora_towntram and not g:IsPlayer()) then -- in the air, on the tram, seated, in noclip
		local at, yaw, a = K.stood(p)
		h.on = nil
		if at then h.at, h.yaw, u = at, yaw, a or up else h.loose = true end
	end
	h.n = u and u.area or Town.HOME
	return h
end

local function land(p, h, why)
	local at, yaw, n = nil, h.yaw, h.n
	if up then
		local u = n == up.area and up or KH2Sora.TownMore and KH2Sora.TownMore.area(n)
		if not u then u, n, h.loose = up, up.area, true end
		if h.on ~= nil and not (IsValid(h.on) and h.on:GetPos():DistToSqr(h.foot) < 64) then h.loose = true end -- (what he stood on is gone)
		if not h.loose and K.free(p, h.at + Vector(0, 0, 1)) then at = h.at + Vector(0, 0, 1) else
			at = h.at
			at, yaw = K.place(p, at, u)
			yaw = yaw or h.yaw
		end
	end
	K.bring(p, at or Vector((p:EntIndex() % 9 - 4) * ROW, 0, Town.FLOOR + 1), yaw)
	h.back = true
	KH2Sora.TownArenaMark(p, false)
	local o = p:GetPos()
	KH2Sora.Log("TOWN arena home ply=%d at=%.0f,%.0f,%.0f why=%s", p:EntIndex(), o.x, o.y, o.z, why)
end

local function seat(p)
	if A.ring == nil then -- (now: a new solid is known to GMod's traces only a tick after it was made)
		A.ring = false
		for _, s in ipairs(Hidden.spots(A.r)) do
			A.ring = A.ring or KH2Sora.RingFind(Vector(s[1], s[2], Hidden.TOP), nil, A.r, true) or false
		end
	end
	if not A.ring then return false end
	local from = 1
	for i, q in ipairs(A.trip and A.trip.all or {}) do if q == p then from = i end end
	for i = from, from + game.MaxPlayers() do
		local s = Hidden.seat(A.ring, i)
		local at = Vector(s.x, s.y, s.z + 1)
		if K.free(p, at) or i == from + game.MaxPlayers() then
			K.bring(p, at, s.yaw)
			KH2Sora.TownArenaMark(p, true)
			if homes[p] then homes[p].up = true end
			return
		end
	end
end

-- ---------------------------------------------------------------- the ways
local function fights(p) return p:GetNW2Float("kh2sora_introt", 0) ~= 0 end -- (sv_boss.lua: from the fight's start until he is out of it)
local function down(p) return KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(p) > 0 end
local THERE = { to = Hidden.AREA, any = true, put = seat,
	stop = function(p) return K.fighter(p) or not KH2Sora.IsSora(p) end,
	wait = function(p)
		for _, q in ipairs(A and A.trip and A.trip.list or {}) do if q == p then return true end end
		return false
	end,
	over = function(p, why) if why ~= "done" and why ~= "anew" and homes[p] and not homes[p].up and p:Alive() then homes[p] = nil end end, -- (he has stayed where he was)
}
local function homeward(p, h, why)
	KH2Sora.TownFade(p, { to = h.n, any = true, stop = fights, put = function() land(p, h, why) end, over = function() if h.back and homes[p] == h then homes[p] = nil end end }) -- (== h: he may be on his way up again, with a new one)
end

function KH2Sora.TownArenaLeave(p, still, out, over)
	local h = homes[p]
	if not h or not h.up or h.back then return false end
	KH2Sora.TownFade(p, { to = h.n, any = true,
		stop = function(q) return not still(q) and (down(q) or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(q) ~= nil) end, -- (beaten, or the boss is, while it got dark. Over in another way: home all the same)
		put = function(q)
			out(q)
			land(q, h, "quit")
		end,
		over = function(q)
			over(q)
			if h.back and homes[q] == h then homes[q] = nil end
		end })
	return true
end

local function look(p, h) -- one who is up there, or whose place we keep
	if KH2Sora.TownPassing(p) then return end
	if not p:Alive() then return end -- (his new life: h.new)
	if h.new then
		land(p, h, "life")
		homes[p] = nil
		return
	end
	local at = p:GetPos()
	if not KH2Sora.TownArenaIn(at) then -- (an admin's goto)
		homes[p] = nil
		KH2Sora.TownArenaMark(p, false)
		return KH2Sora.Log("TOWN arena away ply=%d", p:EntIndex())
	end
	if Hidden.under(at.z) and K.walks(p) then seat(p) end
	if fights(p) or down(p) then return end
	local g, farewell = nil, nil
	if KH2Sora.BossScene then g, farewell = KH2Sora.BossScene(p) end
	if g and (farewell or not Hidden.homeward(g, Finish.END, Load.OUT) or KH2Sora.BossFarewellDue ~= nil and KH2Sora.BossFarewellDue(p)) then return end -- (D-BOSS-604: the farewell comes first)
	homeward(p, h, h.here and "here" or "fight")
end

local function trip()
	local t = A.trip
	local all = true
	for i = #t.list, 1, -1 do
		local p = t.list[i]
		if not IsValid(p) or not KH2Sora.TownPassing(p) or not p:Alive() or not KH2Sora.IsSora(p) then table.remove(t.list, i) elseif not KH2Sora.TownFaded(p) then all = false end
	end
	if #t.list > 0 and not all then return end
	A.trip = nil
	t.go(t.list[1] and A.ring or nil, t.list[1])
end

function KH2Sora.TownArenaLife(p) -- sv_town.lua: a new life; home at once, so that nobody sees the Sandlot in between -> true
	local h = homes[p]
	if not h or not up then return false end
	KH2Sora.TownFadeStep(p, "stop")
	land(p, h, "life")
	homes[p] = nil
	return true
end

-- who was away is here again and has his ground
local function again()
	local now = CurTime()
	for id, l in pairs(left) do if now - l.t > Hidden.STAY then left[id] = nil end end
	for _, p in ipairs(player.GetAll()) do
		local l = not p:IsBot() and left[p:SteamID64() or ""]
		if l and (K.fighter(p) or KH2Sora.TownPassing(p) or homes[p]) then -- (he has begun something new: his old place is forgotten)
			left[p:SteamID64()], l = nil, nil
		end
		if l and p:Alive() and K.walks(p) and KH2Sora.TownPlain(p) == l.h.plain and up then
			local u = KH2Sora.TownMore and KH2Sora.TownMore.area(l.h.n)
			if l.h.plain or not u or KH2Sora.TownHas(p, u.key, u.hash) then
				left[p:SteamID64()] = nil
				land(p, l.h, "rejoin")
			end
		end
	end
end

-- somebody else on the arena's floor, or fallen off it: home with him too. A pilot, a builder on his own platform, one in noclip is none of ours; a duel up there is left alone while it lasts
-- -> is the floor needed still
local function strangers()
	local need, e, sat = false, KH2Sora.TownArenaFloor(), nil
	for _, p in ipairs(player.GetAll()) do
		if not homes[p] and p:Alive() then
			local z = p:GetPos()
			if not K.walks(p) or p:InVehicle() or not KH2Sora.TownArenaIn(z) then A.trod[p] = nil
			elseif p:OnGround() then A.trod[p] = p:GetGroundEntity() == e and Hidden.lies(z.z) or nil end -- (his height too: a tick after a teleport GMod still names the ground of before)
			if A.trod[p] and not fights(p) then
				need = true
				if not K.fighter(p) and not KH2Sora.TownPassing(p) and (p:OnGround() or Hidden.under(z.z)) then
					homes[p] = homeOf(p)
					homes[p].here, homes[p].up = true, true
					KH2Sora.TownArenaMark(p, true)
				end
			end
		end
	end
	for v in pairs(need and {} or seats()) do need = need or KH2Sora.TownArenaIn(v:GetPos()) and Hidden.lies(v:WorldSpaceAABB().z) end -- (it has landed on it)
	return need
end
local function ours() -- somebody who was taken up is there still, or his boss
	for p, h in pairs(homes) do if p:Alive() and not h.back then return true end end -- (home, only his screen is not light yet: they may call again at once)
	for _, e in ipairs(ents.FindByClass("kh2sora_boss")) do if IsValid(e) and KH2Sora.TownArenaIn(e:GetPos()) then return true end end -- (his end scene, KH2's game over)
	return false
end

local function tick()
	for p in pairs(homes) do
		KH2Sora.TownFadeStep(p)
		if not IsValid(p) then homes[p] = nil end
	end
	if next(left) ~= nil then again() end
	if A then
		floor()
		if A.trip then trip() end
	end
	for p, h in pairs(homes) do look(p, h) end
	if A and not A.trip and not strangers() and not ours() then
		local light = true -- (the floor stays until their screens are light again: their PCs go by it, so that they do not take the Sandlot under it for the place they come through)
		for p, h in pairs(homes) do light = light and not (p:Alive() or KH2Sora.TownArenaUp(p) and not p:IsBot()) end -- (nor from under one who is beaten and looks on, until his new life. A bot does not look)
		if light then close() end
	end
	if not A and next(homes) == nil and next(left) == nil then stop() end
end
local HOOKS = {
	Tick = tick,
	PostCleanupMap = function() if A then floor() end end,
	PlayerSpawn = function(p) if homes[p] then homes[p].new = true end end, -- (while the town stands sv_town.lua asks TownArenaLife; else the next tick)
	PlayerDisconnected = function(p)
		local h = homes[p]
		homes[p] = nil
		KH2Sora.TownFadeStep(p, true)
		if h and h.up and not h.back and not p:IsBot() and p:SteamID64() then left[p:SteamID64()] = { h = h, t = CurTime() } end
	end,
}
function begin() for ev, fn in pairs(HOOKS) do hook.Add(ev, HOOK, fn) end end
function stop() for ev in pairs(HOOKS) do hook.Remove(ev, HOOK) end end

function KH2Sora.TownArenaGo(list, r, go)
	if A and (A.trip or ours()) then return false, Hidden.LINES.busy end
	local at, was, who = {}, A and A.was or {}, A and A.who or {} -- (the floor of the fight before still stands: what lies on it from then is no less its own)
	for _, p in ipairs(list) do at[p], who[p] = homeOf(p), true end -- (before the floor is there)
	if not A then for _, e in ipairs(things()) do was[e] = true end end
	if not floor() then return false end
	A = { r = r, was = was, who = who, trod = {}, trip = { list = {}, all = list, go = go } } -- (the floor may still be there, under a duel or a plane)
	begin()
	for i, p in ipairs(list) do
		A.trip.list[i] = p
		homes[p] = at[p]
		KH2Sora.Say(p, Hidden.LINES.go)
		local h = homes[p]
		KH2Sora.Log("TOWN arena ply=%d home=%.0f,%.0f,%.0f area=%d%s", p:EntIndex(), h.at.x, h.at.y, h.at.z, h.n, h.loose and " near" or "")
		KH2Sora.TownFade(p, THERE)
	end
	KH2Sora.Log("TOWN arena up n=%d r=%.0f", #list, r)
	return true
end
