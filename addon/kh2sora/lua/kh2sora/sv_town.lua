-- Twilight Town, server (plan 2026-12-24, Task 5): puts the ground up on the map gm_twilight_town while kh2sora_feature_town is 1, keeps it there, and
-- puts players on it. On every other map, and with the switch 0, there is no entity, no hook and no table read: only the switch's callback (that map)
-- and the commands stand here.
--   KH2Sora.TownDay(day, by) -> ok, why     another day of the area (kh2sora_town_day: 0, 1 = its days in Town.AREAS), for everyone. by = the player who asks (he
--       is told why not) | nil. The clients hear it first and make their screens dark; the ground changes Load.LEAD s later, the last of several counts. Nobody is stopped. Not in a boss fight or a duel, not a day this build lacks
--   kh2sora_set_town_day 0|1 (host / admin)     the same from the menu, remembered as the host's other settings
--   KH2Sora.TownBring(ply, at, yaw)     puts him there as KH2 does between two areas: his Drive Form goes along (below)
--   KH2Sora.TownPut(ply) -> bool        onto the nearest free place (of the area he is in), upright, standing still
--   kh2sora_dbg_town 1|0 (host, kh2sora_debug_tools 1)      the area on any map, LIFT over its ground
-- Each player's own ground is held against this one (his ConVar kh2sora_town_has; bots have the server's): who has another or none stands on the map's plain
-- floor, and the ground is not solid for him (sh_town.lua). Until his word is here he stands there too; then he is put on the ground once.
-- The other areas of the town (kh2sora_feature_townareas; only the Sandlot has days, and everybody begins there): sv_townload.lua, KH2Sora.TownMore while they stand
-- kh2sora_town_day always says which day stands: one that is refused or missing is put back there. Global2 "kh2sora_town_days" = the days that can be had
-- Log: "TOWN ply= plain= has=" (each word of his), "TOWN on key= pieces= hash=", "TOWN off why=", "TOWN day key= up= aside= away= ms=", "TOWN day stays key= why=", "TOWN day refused ..", "TOWN day none key= why=", "TOWN back ply= at="; each piece "TOWN built side= piece= .."
local Town, TownDay, Actor = KH2Sora.Town, include("kh2sora/core/townday.lua"), include("kh2sora/core/actor.lua")
assert(TownDay and Actor, "kh2sora: a core file of sv_town.lua did not load")
local NetEnd, Load = include("kh2sora/core/netend.lua"), KH2Sora.TownLoad
assert(NetEnd, "kh2sora: core/netend.lua did not load")
local Pass = KH2Sora.TownPass
local CLASS, SWITCH, ID = "kh2sora_town", "kh2sora_feature_town", "kh2sora_town"
local HAS, NW = "kh2sora_town_has", "kh2sora_town_plain"
local DAY, DAYS = "kh2sora_town_day", "kh2sora_town_days"
local SOFT = 3 -- s after a change in which no fall hurts: they come down from what has gone (ours)
local STOOD = 0.5 -- s on the ground before a place counts as one he stood on
local HINT, HINT_AGAIN = "This is tied to the ground of Twilight Town. Remove it with a left click.", 10 -- s: to one player not more often
local ORB = "kh2sora_driveorb"
local LIFT = 3000 -- u (the trial's: over whatever stands on a map)
local HERE = game.GetMap() == Town.MAP
local HOME = Town.HOME

local up = nil -- the area that stands: { area = row's number, base = Vector, ents, days = { [0] = one .. } (the tables themselves are not kept: TownOnly), day = the one
-- that stands, and its key, hash, pieces, spots, lo, hi }
local test = false
local coming = nil -- { day, at = when its ground comes }: the clients are getting dark for it
local turn, fights, fighter
local stood = setmetatable({}, { __mode = "k" }) -- ply -> { since, pos, yaw }
local word = setmetatable({}, { __mode = "k" }) -- ply -> what he said last
local heard = setmetatable({}, { __mode = "k" }) -- ply -> from when on another word of his counts
local AGAIN = 0.5 -- s (ours): a client that changes it all the time neither fills the log nor is moved each tick
local flew = setmetatable({}, { __mode = "k" }) -- ply -> true: he is in noclip, or was until this tick
local hinted = setmetatable({}, { __mode = "k" }) -- ply -> when he read HINT

local function on()
	local cv = GetConVar(SWITCH)
	return test or HERE and cv ~= nil and cv:GetBool()
end
-- NextBots walk on areas of the engine's navmesh, made from the same table (sv_townnav.lua). The same ground again: nothing is done there
local function nav()
	if KH2Sora.TownNav then KH2Sora.TownNav(up and KH2Sora.TownTable(up.key), up and { up.base.x, up.base.y, up.base.z }, up and KH2Sora.TownMore and KH2Sora.TownMore.grounds()) end
end
-- the area he is in: the one that stands, or with several the one round him
local function round(ply) return KH2Sora.TownMore and KH2Sora.TownMore.of(ply) or up end
-- Not solid or not drawn any more: something takes it away (the remover does that a second before the end), or a client would not have it.
-- wasSolid: only what the engine did call solid can be lost, or a piece would be made anew each tick
local function gone(e) return not IsValid(e) or e:IsMarkedForDeletion() or e.wasSolid and not e:IsSolid() or e:GetNoDraw() end

local function make(u, i) -- u = `up`, or another area's (sv_townload.lua: area, base, pieces, ents, key, hash)
	local p = u.pieces[i]
	local e = ents.Create(CLASS)
	if not IsValid(e) then return end
	local b = u.base -- (whole units: the piece itself knows the rest, entities/kh2sora_town.lua Build)
	e:SetPos(Vector(math.floor(b.x + p.at[1] + 0.5), math.floor(b.y + p.at[2] + 0.5), math.floor(b.z + p.at[3] + 0.5)))
	e:SetArea(u.area)
	e:SetPiece(i)
	e:SetKey(u.key)
	e:SetHash(u.hash)
	e:SetOrigin(u.base)
	e:Spawn()
	e.wasSolid = e:IsSolid()
	u.ents[i] = e
end
-- Not from the piece's OnRemove: that also runs while the map is taken down, where a new entity must not be made
local function restore(u)
	u = u or up
	for i = 1, #u.pieces do
		local e = u.ents[i]
		if not Pass.stands(u.pieces[i], u.open) then -- (what closes a passage while it is open, its sides while it is closed: sv_townload.lua)
			if IsValid(e) then
				e:SetNotSolid(true)
				e:Remove()
			end
			u.ents[i] = nil
		elseif gone(e) then
			make(u, i)
			if IsValid(e) then e:Remove() end
			up.fresh = 2
		elseif not e.built and e.again and CurTime() >= e.again then -- GMod did not make it solid the first time
			e:Build()
			if e.built then e.wasSolid, up.fresh = e:IsSolid(), 2 end
		end
	end
	if KH2Sora.TownTramKeep then KH2Sora.TownTramKeep(u) end
end

-- ---------------------------------------------------------------- players
local MINS, MAXS = Vector(-16, -16, 0), Vector(16, 16, 72)
local function free(ply, at, own) -- own: his body as it is now (ducked), else a standing one
	return not util.TraceHull({ start = at, endpos = at, mins = own and ply:OBBMins() or MINS, maxs = own and ply:OBBMaxs() or MAXS, mask = MASK_PLAYERSOLID, filter = KH2Sora.NotTown(ply, ply) }).StartSolid
end
local function put(ply, at, yaw, reset)
	if ply:InVehicle() then ply:ExitVehicle() end
	ply:SetPos(at)
	ply:SetEyeAngles(Angle(0, yaw, 0))
	ply:SetLocalVelocity(Vector(0, 0, 0))
	if reset and KH2Sora.Reset then KH2Sora.Reset(ply, "tp") end
end
-- upright, at rest, at that place: through the town's dark doors (sv_townload.lua), to its hidden arena and back (sv_townarena.lua). As KH2 does it between two areas: his Drive Form stays with its gauge, his HP and MP too (an
-- area takes them only with a program of its own: PUBLIC OpenKH area script "Recov" ; DATA: none free play ends on in Twilight Town has one). By the way in which a boss lets go of him
-- (sh_move.lua held_form). A jump, a swing, a Limit, an item not used yet, a lock-on, the skateboard are over (the board: ours, not known of KH2)
local function bring(p, at, yaw)
	if p:InVehicle() then p:ExitVehicle() end
	if p:GetMoveType() ~= MOVETYPE_WALK then p:SetMoveType(MOVETYPE_WALK) end
	if KH2Sora.DriveCut then KH2Sora.DriveCut(p) end -- (a change into a form that is cut off here costs nothing)
	if p.GetMode and p:GetMode() ~= 0 then
		p.kh2sora_held_form = p.GetKS_form and p:GetKS_form() or nil
		p:SetMode(0)
		if p.GetHitSeq then p:SetHitDone(p:GetHitSeq()) end -- (a blow that waits for his next step stays behind)
		if KH2Sora.ItemsReset then KH2Sora.ItemsReset(p, "tp") end
	end
	if p.SetLockTarget then
		p:SetLockTarget(NULL)
		p:SetAutoTarget(NULL)
		p:SetAutoHold(0)
	end
	if p.GetBoardQ then p:SetBoardA(Vector(p:GetBoardQ().x, 0, 0)) end -- (off the skateboard and its rail; nor on one he has just asked for)
	put(p, at, yaw)
	if p.SetYaw then p:SetYaw(yaw) end
end
KH2Sora.TownBring = bring
-- the plain floor lies under the whole area on our own map; the test command's area hangs in the air of another one: who has no ground stays below, where he is
local function world(s, plain, u)
	u = u or up
	return Vector(u.base.x + s.x, u.base.y + s.y, (plain and Town.FLOOR or u.base.z + s.z) + 1)
end
local function others(ply, u)
	local taken = {}
	for _, p in ipairs(player.GetAll()) do
		if p ~= ply and p:Alive() then taken[#taken + 1] = p:GetPos() - (u or up).base end
	end
	return taken
end
local function place(ply, near, u) -- near: the nearest place to him, or to that Vector ; u: of that area -> where | nil, yaw, is it free (else the one with the most room)
	u = u or up
	local plain = KH2Sora.TownPlain(ply)
	if plain and not HERE then return nil end
	local s, room = Town.pick(u.spots, others(ply, u), near and (near == true and ply:GetPos() or near) - u.base or nil, function(q) return free(ply, world(q, plain, u)) end)
	return s and world(s, plain, u), s and s.yaw, room
end

function KH2Sora.TownPut(ply, u) -- (u: only from in here)
	if not up then return false end
	local at, yaw = place(ply, true, u or round(ply))
	if not at then return false end
	put(ply, at, yaw, true)
	return true
end

-- a fall ends where he last stood, or on a free place
local function back(ply)
	local w = stood[ply]
	if w and w.pos and free(ply, w.pos + Vector(0, 0, 1), true) then
		put(ply, w.pos + Vector(0, 0, 1), w.yaw, true)
	else
		KH2Sora.TownPut(ply, w and w.pos and (w.u or up) or nil)
	end
end

-- he may not be where he is (his PC has not that ground): to the Sandlot, where he last stood there
local function home(ply)
	local w = stood[ply]
	if w and w.u then stood[ply] = nil end
	if not (stood[ply] and stood[ply].pos) then return KH2Sora.TownPut(ply, up) end
	back(ply)
	return true
end

-- no noclip, no spectator. Whoever sits in a vehicle counts: the engine gives him MOVETYPE_NOCLIP too
local function walks(ply)
	local mt = ply:GetMoveType()
	return ply:Alive() and (mt ~= MOVETYPE_NOCLIP or ply:InVehicle()) and mt ~= MOVETYPE_OBSERVER and ply:GetObserverMode() == OBS_MODE_NONE
end
-- a piece came back round him, or he flew into it (only: then nothing else is done with him): up onto it, from the lowest height at which he is free of it
local HEIGHTS = { 1, 8, 24, 72 }
-- by a little, with no new start: the mover of a Sora takes a SetPos beside others for a push of the engine's and puts him back (sh_move.lua MoveBy)
local function shove(ply, by)
	if KH2Sora.MoveBy then KH2Sora.MoveBy(ply, by) else ply:SetPos(ply:GetPos() + by) end
end
local function pieces(u) -- (no holes: a passage's pieces come and go)
	local out = {}
	for i = 1, #u.pieces do out[#out + 1] = u.ents[i] end
	return out
end
local function lift(ply, only)
	if not walks(ply) or ply:InVehicle() or KH2Sora.TownPlain(ply) then return end
	local at = ply:GetPos()
	local ask = { start = at, endpos = at, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), mask = MASK_SOLID, filter = pieces(round(ply)), whitelist = true, ignoreworld = true }
	if not util.TraceHull(ask).StartSolid then return end
	for _, h in ipairs(HEIGHTS) do
		ask.start = at + Vector(0, 0, h)
		local tr = util.TraceHull(ask)
		if tr.Hit and not tr.StartSolid then return shove(ply, tr.HitPos - at) end
	end
	if not only then back(ply) end
end
local function watch(ply)
	local w = stood[ply]
	if not walks(ply) then
		if w then w.since = nil end
		flew[ply] = ply:Alive() and ply:GetMoveType() == MOVETYPE_NOCLIP or nil
		return
	end
	if flew[ply] then
		flew[ply] = nil
		lift(ply, true)
	end
	local at, u = ply:GetPos(), round(ply)
	local q = at - u.base
	local fell = Town.fell(u.lo, u.hi, q.x, q.y, q.z)
	-- (fell first: a tick after a teleport GMod still says he stands on the piece)
	if not fell and not ply:InVehicle() and ply:OnGround() and KH2Sora.IsTownGround(ply:GetGroundEntity()) and not ply:GetGroundEntity().kh2sora_towntram then
		if not w then w = {} stood[ply] = w end
		w.since = w.since or CurTime()
		if CurTime() - w.since >= STOOD then w.pos, w.yaw, w.u = at, ply:EyeAngles().y, u ~= up and u or nil end
		return
	end
	if w then w.since = nil end
	if not fell or not HERE and KH2Sora.TownPlain(ply) then return end
	back(ply)
	local b = ply:GetPos() - u.base
	KH2Sora.Log("TOWN back ply=%d at=%.0f,%.0f,%.0f from=%.0f,%.0f,%.0f", ply:EntIndex(), b.x, b.y, b.z, q.x, q.y, q.z)
end

-- Every PC hears once on which floor he stands, also when it is the town's, and a bot's: a value the server never set is not empty on the clients, a newcomer
-- gets there what the first player had while he was joining (measured with the looks). In his second second: the first is what the others then get
local came = setmetatable({}, { __mode = "k" }) -- player -> when he was first seen, false = said
local function tell(ply)
	if came[ply] == false then return end
	came[ply] = came[ply] or CurTime()
	if CurTime() - came[ply] < 1 then return end
	came[ply] = false
	local plain = KH2Sora.TownPlain(ply)
	if ply:GetNW2Var(NW) ~= plain then ply:SetNW2Bool(NW, plain) end
end
-- has he said something new -> true: from now on he stands on another floor than before
local function judge(ply, now) -- (now: a new life and a new day do not wait)
	if ply:IsBot() then return false end
	local his = ply:GetInfo(HAS)
	if word[ply] == his or not now and CurTime() < (heard[ply] or 0) then return false end
	word[ply] = his
	heard[ply] = his ~= "" and CurTime() + AGAIN or heard[ply] -- (none yet: his first is taken as it comes)
	local plain = Town.plain(his, Town.tag(up.key, up.hash))
	KH2Sora.Log("TOWN ply=%d plain=%d has=%s", ply:EntIndex(), plain and 1 or 0, his == "" and "-" or his:sub(1, 60))
	if not KH2Sora.TownMark(ply, plain) then return false end
	ply:SetNW2Bool(NW, plain)
	stood[ply] = nil
	return true
end
-- the ground is solid for him now, and he is under it: up, once. (Who loses it falls 4 u.)
local function rise(ply)
	if not judge(ply) or KH2Sora.TownPlain(ply) or not walks(ply) or ply:InVehicle() or KH2Sora.TownArenaUp(ply) then return end
	if fighter(ply) then lift(ply) else KH2Sora.TownPut(ply) end -- (out of a duel or a boss fight nobody gets by this)
end

-- ---------------------------------------------------------------- the hooks: only while the ground stands
local function refuse(_, ent)
	if KH2Sora.IsTownGround(ent) then return false end
end
local function holds(ent) -- is ground of ours in what is tied together with it
	if not IsValid(ent) or ent:IsPlayer() then return false end
	for _, e in pairs(constraint.GetAllConstrainedEntities(ent) or {}) do
		if KH2Sora.IsTownGround(e) then return true end
	end
	return false
end
local HOOKS = {
	Tick = function()
		if coming and (CurTime() >= coming.at or fights()) then turn() end
		restore()
		local more = KH2Sora.TownMore
		if more then more.tick() end
		local fresh = up.fresh > 0 -- (this tick and the next: GMod may know a new solid only then)
		if fresh then up.fresh = up.fresh - 1 end
		for _, ply in ipairs(player.GetAll()) do
			rise(ply)
			tell(ply)
			if fresh then lift(ply) end
			if not KH2Sora.TownArenaUp(ply) and not (more and more.player(ply)) then watch(ply) end -- (up in the hidden arena: sv_townarena.lua looks after him)
		end
	end,
	PostCleanupMap = function()
		restore()
		if KH2Sora.TownMore then KH2Sora.TownMore.restore() end
		nav()
	end,
	PlayerSpawn = function(ply, transition)
		stood[ply], flew[ply] = nil, nil
		judge(ply, true)
		if transition or KH2Sora.TownArenaLife and KH2Sora.TownArenaLife(ply) then return end -- (beaten in the hidden arena: his new life begins where he was called)
		local at, yaw = place(ply)
		if at then put(ply, at, yaw) end -- (the new life resets Sora itself)
	end,
	ShouldCollide = KH2Sora.TownCollide,
	PhysgunPickup = refuse, GravGunPunt = refuse, GravGunPickupAllowed = refuse, CanPlayerUnfreeze = refuse, CanDrive = refuse,
	CanTool = function(ply, tr, name, tool, button)
		if not tr then return end
		if KH2Sora.IsTownGround(tr.Entity) then
			if not KH2Sora.TownTool(name, tool, button) then return false end
		elseif Town.sweeps(name, button) and holds(tr.Entity) then
			if button == 2 and CurTime() - (hinted[ply] or -HINT_AGAIN) >= HINT_AGAIN and KH2Sora.Say then -- (no button named: an addon that only asks)
				hinted[ply] = CurTime()
				KH2Sora.Say(ply, HINT)
			end
			return false -- (all that others have tied to the ground would go with it, too)
		end
	end,
	CanProperty = function(ply, _, ent) return refuse(ply, ent) end,
	GetFallDamage = function() if CurTime() < up.soft then return 0 end end,
}

-- ---------------------------------------------------------------- another day (rules: core/townday.lua)
local function plain(v) return { v.x, v.y, v.z } end
local function gather(old, risen) -- old = the pieces that have just gone, risen = players who are put elsewhere: who and what may stand in the way of new ground: { ent, lo, hi, person, group } .. in the area's own axes
	local out, seen, groups = {}, {}, 0
	local function add(e, lo, hi, person, group) out[#out + 1] = { ent = e, lo = plain(lo - up.base), hi = plain(hi - up.base), person = person, group = group } end
	local function goes(e) return IsValid(e) and not e:IsPlayer() and not KH2Sora.IsTownGround(e) and not IsValid(e:GetParent()) end
	for _, e in ipairs(ents.GetAll()) do
		if e:IsPlayer() then
			if walks(e) and not e:InVehicle() and not risen[e] and not KH2Sora.TownPlain(e) then add(e, e:GetPos() + e:OBBMins(), e:GetPos() + e:OBBMaxs(), true) end -- (else his seat goes, and he with it)
		elseif e:GetClass() == ORB then
			if e.orb and not e.taken then add(e, e:Where() - Vector(1, 1, 0), e:Where() + Vector(1, 1, 1), false) end -- (nothing solid; its own GetPos is that of its last turn)
		elseif goes(e) and not seen[e] then
			if Actor.is(e) then
				local lo, hi = e:WorldSpaceAABB()
				add(e, lo, hi, true)
			elseif e:GetMoveType() == MOVETYPE_VPHYSICS and e:IsSolid() and IsValid(e:GetPhysicsObject()) then
				local set = {}
				for _, g in ipairs(old) do set[g] = g end -- (what is tied to the ground is not one thing because of that)
				constraint.GetAllConstrainedEntities(e, set)
				groups = groups + 1
				for _, x in pairs(set) do
					if goes(x) and not Actor.is(x) and not seen[x] then
						seen[x] = true
						local lo, hi = x:WorldSpaceAABB()
						add(x, lo, hi, false, groups)
					end
				end
			end
		end
	end
	return out
end
local function whereIs(e) return e:GetClass() == ORB and e:Where() or e:GetPos() end
local function shift(e, by)
	if e:GetClass() == ORB then
		e:Shift(by)
	elseif e:IsRagdoll() then
		for i = 0, e:GetPhysicsObjectCount() - 1 do
			local p = e:GetPhysicsObjectNum(i)
			if IsValid(p) then p:SetPos(p:GetPos() + by) end
		end
	else
		e:SetPos(e:GetPos() + by)
	end
end
local function wake(b)
	if b.ent:GetClass() == ORB then return b.ent:Loose() end
	local p = not b.person and b.ent:GetPhysicsObject()
	if p and IsValid(p) and p:IsMotionEnabled() then p:Wake() end
end
local function settle(was, now, old, risen) -- -> how many went up, aside, away
	local bodies = gather(old, risen)
	local what = TownDay.settle(was, now, bodies)
	local n, list, off = { up = 0, aside = 0, away = 0 }, {}, {}
	for i, b in ipairs(bodies) do
		b.what = what[i]
		if b.what then list[#list + 1] = b end
	end
	-- the things first, and of the persons the highest: whoever stands on another finds his place free
	table.sort(list, function(a, b)
		if a.person ~= b.person then return b.person end
		return a.lo[3] > b.lo[3]
	end)
	for _, b in ipairs(list) do
		local w, e = b.what, b.ent
		local by = w.up and Vector(0, 0, w.up) or w.x and Vector(w.x, w.y, 0)
		if by then
			if not e:IsPlayer() then
				shift(e, by)
			elseif free(e, e:GetPos() + by, true) then
				shove(e, by)
			else
				KH2Sora.TownPut(e, up)
			end
			if w.up then n.up = n.up + 1 else n.aside = n.aside + 1 end
		elseif w.away then
			off[#off + 1] = b
			n.away = n.away + 1
		end
		wake(b)
	end
	local gone, taken = {}, {}
	for _, b in ipairs(bodies) do if not b.ent:IsPlayer() and not (b.what and b.what.away) then taken[#taken + 1] = whereIs(b.ent) - up.base end end
	for _, b in ipairs(off) do
		if b.ent:IsPlayer() then
			KH2Sora.TownPut(b.ent, up)
		elseif not (b.group and gone[b.group]) then
			local set, lo, hi = {}, { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
			for _, o in ipairs(off) do
				if o == b or b.group and o.group == b.group then
					set[#set + 1] = o
					for a = 1, 3 do lo[a], hi[a] = math.min(lo[a], o.lo[a]), math.max(hi[a], o.hi[a]) end
				end
			end
			if b.group then gone[b.group] = true end
			local all, at = others(), Vector((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, lo[3])
			for _, p in ipairs(taken) do all[#all + 1] = p end
			local s = Town.pick(up.spots, all, at)
			if s then
				local to = Vector(s.x, s.y, s.z + 1)
				for _, o in ipairs(set) do shift(o.ent, to - at) end
				taken[#taken + 1] = to
			end
		end
	end
	return n
end

function fighter(p) return KH2Sora.DuelOpp and KH2Sora.DuelOpp(p) or KH2Sora.InBossFight and KH2Sora.InBossFight(p) end
function fights()
	if GetGlobal2String("kh2sora_boss_on", "") == "1" then return true end -- (sv_boss.lua: from the call to the end)
	for _, p in ipairs(player.GetAll()) do
		if fighter(p) then return true end
	end
	return false
end
local function setting() local cv = GetConVar(DAY) return cv and cv:GetInt() or 0 end
local function say(day) -- the setting says what stands
	if setting() ~= day then GetConVar(DAY):SetString(tostring(day)) end
end
local function why(day) return Town.no_day(day, { here = HERE or test, on = on(), days = GetGlobal2String(DAYS, ""), fight = fights() }) end

local function read(area, day) -- a day's ground out of its file -> what is kept of it | nil, why
	local t, hash = KH2Sora.TownTable(area.days[day + 1])
	if not t then return nil, hash end
	local lo, hi = Town.box(t)
	return { key = area.days[day + 1], hash = hash, spots = Town.spots(t, game.MaxPlayers() + 16), lo = lo, hi = hi }
end
local function stand(day) -- that day's ground becomes the area's -> { [ply] = true }: those for whom there is ground now and was none before
	local d, risen = up.days[day], {}
	up.day, up.ents = day, {}
	for _, k in ipairs({ "key", "hash", "spots", "lo", "hi" }) do up[k] = d[k] end
	for ply, w in pairs(stood) do if not w.u then stood[ply] = nil end end -- (where one stood yesterday may be inside something today; not in another area)
	up.pieces = KH2Sora.TownPieces(up.key)
	-- each player's own ground is held against this one, before there is anything solid
	word = setmetatable({}, { __mode = "k" })
	for _, ply in ipairs(player.GetAll()) do
		if judge(ply, true) and not KH2Sora.TownPlain(ply) then risen[ply] = true end
	end
	restore()
	return risen
end
-- the ground of the old day must not go before the screens are dark: said first, changed Load.LEAD s later (the word and the new ground go the same way to a client, so he
-- hears it that much earlier too). Who has not heard it is dark at once when his picture goes (cl_townload.lua)
local function tell(day) -- nil: it does not come
	net.Start("kh2sora_town_go") -- (sv_townload.lua)
	net.WriteUInt(day and 1 or 3, 2)
	net.WriteUInt(0, 8)
	if day then net.WriteUInt(day, 8) end
	NetEnd.all()
end
local function stay()
	if not coming then return end
	coming = nil
	tell(nil)
end
function turn()
	local day = setting()
	if day == up.day then return stay() end
	local no = why(day)
	if no then
		stay()
		say(up.day)
		return KH2Sora.Log("TOWN day stays key=%s why=%s", up.key, no)
	end
	if not coming or coming.day ~= day then
		coming = { day = day, at = coming and coming.at or CurTime() + Load.LEAD }
		tell(day)
	end
	if CurTime() < coming.at then return end
	local t0, was, old = SysTime(), KH2Sora.TownTable(up.key), up.ents
	local now, hash = KH2Sora.TownTable(up.days[day].key)
	if not now then -- (it was there when the map began)
		KH2Sora.TownOnly(up.key)
		stay()
		say(up.day)
		return KH2Sora.Log("TOWN day stays key=%s why=%s", up.key, hash)
	end
	coming = nil
	if hash ~= up.days[day].hash then up.days[day] = read(Town.AREAS[up.area], day) end -- (Setup has run since)
	for _, e in ipairs(old) do
		if IsValid(e) then
			e:SetNotSolid(true) -- (it goes only at the end of the tick)
			e:Remove()
		end
	end
	local risen = stand(day)
	up.soft = CurTime() + SOFT
	local n = settle(was, now, old, risen)
	for ply in pairs(risen) do
		if walks(ply) and not ply:InVehicle() then KH2Sora.TownPut(ply, up) end
	end
	if KH2Sora.TownMore then KH2Sora.TownMore.world() end
	KH2Sora.TownOnly(up.key)
	KH2Sora.Log("TOWN day key=%s pieces=%d hash=%s up=%d aside=%d away=%d ms=%.1f", up.key, #up.pieces, up.hash, n.up, n.aside, n.away, (SysTime() - t0) * 1000)
	nav()
end

local function down(why)
	stay()
	if KH2Sora.TownMore then KH2Sora.TownMore.down() end
	if KH2Sora.TownAreas then KH2Sora.TownAreas(nil) end -- (they may just be on their way)
	if KH2Sora.TownTramDown then KH2Sora.TownTramDown() end
	if KH2Sora.TownArenaOn then KH2Sora.TownArenaOn(nil) end
	for ev in pairs(HOOKS) do hook.Remove(ev, ID) end
	for _, e in ipairs(ents.FindByClass(CLASS)) do e:Remove() end
	up = nil
	for ply in pairs(stood) do stood[ply] = nil end
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.TownMark(ply, false) then ply:SetNW2Bool(NW, false) end
	end
	SetGlobal2String(DAYS, "")
	nav()
	KH2Sora.Log("TOWN off why=%s", why)
end

local TOOLS = { read = read, free = free, restore = restore, put = put, bring = bring, place = place, walks = walks, home = home, fighter = fighter, nav = nav, key = function() return up and up.key end,
	stood = function(ply) local w = stood[ply] return w and w.pos, w and w.yaw, w and w.u end } -- for sv_townload.lua and sv_townarena.lua
KH2Sora.TownTools = TOOLS -- (sv_townload.lua TownFade on a map without the town)
local toldOwner = false
local function raise()
	local n = HOME
	local area, days, have, no = Town.AREAS[n], {}, {}, {}
	-- all its days are looked at now, while the map begins: the menus know which there are, and each client can hold its own tables against ours before a change
	for i in ipairs(area.days) do
		days[i - 1], no[i - 1] = read(area, i - 1)
		if days[i - 1] then have[#have + 1] = i - 1 end
	end
	local day = setting()
	if not days[day] and have[1] then
		KH2Sora.Log("TOWN day none key=%s why=%s", tostring(area.days[day + 1]), tostring(no[day]))
		day = have[1]
	end
	if not have[1] then
		KH2Sora.Log("TOWN off why=%s key=%s", no[0], area.days[1])
		if not toldOwner then
			toldOwner = true
			KH2Sora.Log("%s", Town.no_ground(game.IsDedicated()))
		end
		return
	end
	for _, class in ipairs({ CLASS, "kh2sora_towntram" }) do
		for _, e in ipairs(ents.FindByClass(class)) do e:Remove() end -- (out of a save game)
	end
	local base = Vector(area.at[1], area.at[2], area.at[3])
	if not HERE then
		-- (not KH2Sora.MapLine: the ground that has just been taken away is still there in this tick)
		local tr = util.TraceLine({ start = Vector(0, 0, 0), endpos = Vector(0, 0, -32768), mask = MASK_SOLID_BRUSHONLY })
		base = base + Vector(0, 0, math.floor(tr.Hit and not tr.StartSolid and tr.HitPos.z or 0) + LIFT)
	end
	up = { area = n, base = base, fresh = 0, soft = 0, days = days }
	SetGlobal2String(DAYS, table.concat(have, " "))
	stand(day)
	if KH2Sora.TownArenaOn then KH2Sora.TownArenaOn(HERE and up or nil, TOOLS) end
	if KH2Sora.TownAreas then KH2Sora.TownAreas(up, TOOLS) end -- (sv_townload.lua: nothing, or KH2Sora.TownMore a second later)
	KH2Sora.TownOnly(up.key)
	say(day)
	for ev, fn in pairs(HOOKS) do hook.Add(ev, ID, fn) end
	KH2Sora.Log("TOWN on key=%s pieces=%d hash=%s", up.key, #up.pieces, up.hash)
	nav()
	for _, ply in ipairs(player.GetAll()) do
		if walks(ply) and not KH2Sora.TownPlain(ply) then KH2Sora.TownPut(ply, up) end
	end
end

local function look()
	if on() then
		if not up then raise() else turn() end
	elseif up then
		down("switch")
	end
end

local function later() timer.Simple(0, look) end
if HERE then
	cvars.AddChangeCallback(DAY, later, ID)
	cvars.AddChangeCallback("kh2sora_feature_townareas", function()
		timer.Simple(0, function()
			if up then down("the other areas' switch") end
			look()
		end)
	end, ID)
	cvars.AddChangeCallback(SWITCH, later, ID) -- (a tick later: server.cfg may set it before the map's entities are there)
	if on() then
		hook.Add("InitPostEntity", ID, function()
			hook.Remove("InitPostEntity", ID)
			look()
		end)
	end
end

function KH2Sora.TownDay(day, by)
	if up and up.day == day then -- (it stands: also takes back one that was asked for in this tick)
		say(day)
		return true
	end
	local no = why(day)
	if no then
		KH2Sora.Log("TOWN day refused day=%s by=%d why=%s", tostring(day), IsValid(by) and by:EntIndex() or 0, no)
		if IsValid(by) and KH2Sora.Say then KH2Sora.Say(by, no) end
		return false, no
	end
	GetConVar(DAY):SetString(tostring(day))
	later()
	return true
end

concommand.Add("kh2sora_set_town_day", function(ply, _, args)
	local v = tonumber(args[1] or "")
	if v ~= 0 and v ~= 1 then return KH2Sora.AskLog(ply, "ERROR usage: kh2sora_set_town_day 0|1") end
	local by = IsValid(ply) and ply or nil
	if not KH2Sora.HostOrAdmin(by, "town day") then return end -- (sh_player_class.lua: as the host's other settings)
	if KH2Sora.TownDay(v, by) and KH2Sora.HostKeep then KH2Sora.HostKeep(by, DAY, v) end
end, nil, "Host / admin: the Sandlot's day on the Twilight Town map (0 normal, 1 the day of the Struggle)")

concommand.Add("kh2sora_dbg_town", function(ply, _, args)
	local cv = GetConVar("kh2sora_debug_tools")
	if not (cv and cv:GetBool()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town refused: kh2sora_debug_tools is 0") end
	if IsValid(ply) and not (game.SinglePlayer() or ply:IsListenServerHost()) then return KH2Sora.Log("debug: ERROR kh2sora_dbg_town refused: host only") end
	if args[1] ~= "0" and args[1] ~= "1" then return KH2Sora.Log("debug: ERROR usage: kh2sora_dbg_town 0|1") end
	test = args[1] == "1"
	look()
end)
