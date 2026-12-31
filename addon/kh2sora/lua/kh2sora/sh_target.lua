-- Target glue (phase 3 task 8). Shared: sh_move.lua calls these inside the predicted Move, so the client predicts the
-- same auto target / lock / combo context as the server (single player first, spec 9).
--   KH2Sora.HasKeyblade(ply) -> bool              the active weapon is weapon_kh2_keyblade (spec 7: attack only with it)
--   KH2Sora.TargetSora(pos) -> { x, y, z }         Sora's FEET (the hull origin, GMod units) in KH cm / KH axes
--   KH2Sora.TargetCands(ply, pos, keep_ent) -> cands, by_id
--     ents.FindInSphere at pos, radius = max(lockRange, lockRelease) + CAND_MARGIN (KH cm -> units): lockRelease (1500) is
--     larger than lockRange (1200) and Target.keep must still see a lock out to 1500 cm surface distance, else a lock
--     between the two would read as "gone" (both longer with a longer stance slider: KH2Sora.LockRange). keep_ent (the current lock) is added when the sphere missed it.
--     Candidates: NPCs, NextBots, and other players when kh2sora_pvp 1 or my duel opponent (KH2Sora.DuelCanHit, sh_duel.lua)
--     and the boss of my fight (KH2Sora.BossOf; not while his script has the lock-on off: core/actor.lua, nor while he holds me)
--     (never props, never Sora himself). Row (core/target.lua
--     shape): id = EntIndex, centre = the world OBB centre, r = half the smaller horizontal OBB side, h = half the OBB height
--     (GUESS: GMod entities have no KH2 parts; target.lua's `h` is a half height; a degenerate OBB leaves r / h nil, so
--     target.lua uses tgtR / tgtUp). alive: not KH2Sora.IsDead (players Alive(); NPCs / NextBots
--     not Health() <= 0 with GetMaxHealth() > 0) on the server; on the client an
--     NPC's health is not reliably networked, so it counts as alive (HL2 NPCs are removed on death).
--   KH2Sora.LockRange() -> range, release     the lock-on distances now, KH cm (BStance.lock_cm of kh2sora_stance_range)
--   KH2Sora.TargetRow(ply, ent) -> one such row | nil (no target for him): sh_limit.lua's shots, from its own query
--   KH2Sora.TargetAim(c, sora) -> { dx, dz, dist, dy, radius }   core/attack.lua start_air's tgt / Loco's combo_ctx.aim:
--     horizontal vector Sora's feet -> the centre (KH cm), dist = its length, dy = the centre ABOVE Sora's part centre
--     (feet + soraPartUp), radius = c.r (or tgtR).
--   KH2Sora.EdgeAhead(ply, pos, yaw) -> bool   the edge entry's probe (EXE step 4 / EXE; Dusklight
--     combopick.hpp): the hull moved atkEdgeProbe (85 cm) along the facing, laid on the ground plane (length kept); a wall
--     stops it; true = no floor within edgeDrop (24 cm) under the probe's end. GUESS-light: the player hull stands in for
--     KH2's BG sphere (R 90).
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Params = need("kh2sora/core/params.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local Friend = need("kh2sora/core/friend.lua")
local Target = need("kh2sora/core/target.lua")
local BStance = need("kh2sora/core/bstance.lua")
local Actor = need("kh2sora/core/actor.lua")
local Ring = need("kh2sora/core/ring.lua")
local BossGen = need("kh2sora/core/bossgen.lua")

local KEYBLADE = "weapon_kh2_keyblade"
local CAND_MARGIN = 300 -- KH cm past max(lockRange, lockRelease): a big target's centre may lie past its surface (GUESS)
local cvPvp = GetConVar("kh2sora_pvp")
local cvStance = GetConVar("kh2sora_stance_range")

local function P(k) return Params[k].value end

-- Dead for combat: players not Alive(); others Health() <= 0 with a max health (many NextBots report 0 / 0 while alive,
-- so 0 health with no max health counts as alive). Used by sh_target row(), sv_combat kindOf / applyHit, sv_react.
function KH2Sora.IsDead(ent)
	if ent.kh2sora_mob then -- beaten in this very tick, not there yet, leaving: the server's own record; a client has its HP (0 until it is there)
		if SERVER and KH2Sora.MobUp then return not KH2Sora.MobUp(ent) end
		local hp = ent.GetBossHp and ent:GetBossHp()
		return hp ~= nil and hp <= 0
	end
	if ent.kh2sora_orb then return ent.kh2sora_gone == true end -- (Shadow Flare's: no health at all, and the engine's maximum may still be above 0)
	if Actor.boss(ent) then return ent.kh2sora_done == true end -- his HP is his script's sheet (sv_boss.lua), not GMod's health
	if ent:IsPlayer() then return not ent:Alive() or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(ent) > 0 end -- (D-BOSS-80: beaten, not yet GMod's death)
	return ent:Health() <= 0 and ent:GetMaxHealth() > 0
end

-- The boss this player fights now, whatever may be done with him this moment; nil = none, or this player is out of the fight or
-- only watches. sv_boss.lua keeps the NW2Entity (cleared at HP 0, when he is out, at the fight's end); both realms ask the same.
KH2Sora.IsBoss = Actor.boss
function KH2Sora.BossOf(ply)
	local e = ply.GetNW2Entity and ply:GetNW2Entity("kh2sora_boss") or nil
	if not IsValid(e) or not Actor.boss(e) then return nil end
	if SERVER and KH2Sora.BossCanHit and not KH2Sora.BossCanHit(ply, e) then return nil end
	return e
end

-- The boss who has beaten this player while others still fight him (sv_boss.lua; the four newest bosses, D-BOSS-657), from the blow to his next life | nil. He is no fighter any more:
-- only his screen asks, which goes on showing the arena, and his body, which lies on its floor
function KH2Sora.BossFallen(ply)
	local e = ply.GetNW2Entity and ply:GetNW2Entity("kh2sora_fallen") or nil
	return IsValid(e) and e or nil
end

-- ent is his boss, or another body of that one (Larxene's twins, Saix's claymore: sv_bosskin.lua). Told by what every client has: such a body has a number, and lies in the same ring (one fight a server)
function KH2Sora.BossBody(ply, ent)
	local b = KH2Sora.BossOf(ply)
	if not b or b == ent then return b ~= nil end
	return ent.GetBodyNo ~= nil and (ent:GetBodyNo() or 0) > 0 and ent:GetRingX() == b:GetRingX() and ent:GetRingY() == b:GetRingY() and ent:GetRingR() == b:GetRingR()
end
local CAM = {} -- boss -> u
for n, cm in pairs(BossGen.CAMERA) do CAM[n] = Units.khcm_to_u(cm) end
-- The ring this player fights in -> { x, y, z, r, ent = the boss, stop, cam = how far his fighters and their camera go | nil } (u) | nil (no fight). sv_boss.lua networks this fight's own centre and radius (the
-- ConVar may change during it).
function KH2Sora.BossRing(ply)
	local e = KH2Sora.BossOf(ply)
	if not e then return nil end
	local x, y, z, r = Ring.of(e)
	if not x then return nil end
	local n = e.GetBossName and e:GetBossName() or ""
	local stop = BossGen.stop(n, Units.u_to_khcm(r))
	return { x = x, y = y, z = z, r = r, ent = e, stop = stop and Units.khcm_to_u(stop), cam = CAM[n] }
end

function KH2Sora.HasKeyblade(ply)
	local w = ply:GetActiveWeapon()
	return IsValid(w) and w:GetClass() == KEYBLADE
end

function KH2Sora.TargetSora(pos)
	return M.from_gmod(pos.x, pos.y, pos.z)
end

-- a boss: KH2's own lock-on part (core/actor.lua), not his GMod box
local function bossRow(ent)
	local c, t = Actor.point_now(ent), Actor.target(ent)
	local k = M.from_gmod(c.x, c.y, c.z)
	return { id = ent:EntIndex(), x = k.x, y = k.y, z = k.z, r = t.r, h = t.h, up = t.up, alive = true, kind = "boss", ent = ent,
		afar = Actor.swept(ent) or nil, -- (D-BOSS-672: the four new bosses)
		noauto = not Actor.auto(ent) or nil }
end

-- Who could be in anybody's way or sight at all: the players, and every NPC, NextBot and boss of the map (bodies). Looked through once a tick and side,
-- not once a player (mover speed, 2026-12-24: 32 Soras each looked at every entity round them, a quarter to a half of the Move hook). What an entity is it
-- stays for its life, so known[] asks each only once; who is dead, whose enemy, where: always asked anew.
--   KH2Sora.Bodies() -> players, others, known      known[ent] = false: never one of these; "player"
--   KH2Sora.MayTarget(ply, pos, rad) -> list      who of them may be a target of ply within rad (kindOf decides)
local known = setmetatable({}, { __mode = "k" }) -- ent -> "player" | true | false
local young = setmetatable({}, { __mode = "k" }) -- ent -> when first seen: a client may learn a scripted entity's class a little after it came
local YOUNG = 2 -- s: until then a "no" is asked again
local BODY_CLASS, MOB_CLASS = "kh2sora_boss", "kh2sora_mob" -- (the classes with ent.kh2sora_boss)
local plyList, otherList, listAt, listFrame = {}, {}, nil, nil
local count, scanAt, unsure = -1, 0, false
local AGAIN = 0.25 -- s: looked through anew at the latest (another addon can keep our OnEntityCreated from being called, and the count can stay the same by chance)
local function isBody(ent)
	if ent.kh2sora_orb then return false end -- (at once: a "no" that is asked again for YOUNG s means a look through all entities each time)
	local k = known[ent]
	if k == nil then
		k = Actor.is(ent) or ent:GetClass() == BODY_CLASS or ent:GetClass() == MOB_CLASS
		if not k and CLIENT then
			unsure = true
			local now, t = CurTime(), young[ent]
			if not t or now < t then young[ent] = now return false end
			if now - t < YOUNG then return false end
			young[ent] = nil
		end
		known[ent] = k and ent:IsPlayer() and "player" or k
	end
	return k
end
function KH2Sora.Bodies()
	local tick, frame = engine.TickCount(), CLIENT and FrameNumber() or 0
	if listAt ~= tick or listFrame ~= frame then
		local fresh, now, n = listAt == nil, CurTime(), ents.GetCount and ents.GetCount() or -2
		listAt, listFrame = tick, frame
		if not fresh and not unsure and n == count and now >= scanAt and now - scanAt < AGAIN then return plyList, otherList, known end
		count, scanAt, unsure = n, now, false
		plyList, otherList = player.GetAll(), {}
		local all = ents.GetAll()
		for i = 1, #all do
			local ent = all[i]
			if known[ent] ~= false and isBody(ent) and not ent:IsPlayer() then otherList[#otherList + 1] = ent end
		end
	end
	return plyList, otherList, known
end
hook.Add("OnEntityCreated", "kh2sora_bodies", function() listAt = nil end)
local FAR = 128 -- u on top of his size: the engine's own box of him may be larger than his body (GUESS, more than any seen)
local ORB_R = 20 -- cm: DATA B_EX360.mdlx collision row 0 (type 3, a ball on the object itself)
local function row(ent, kind)
	if kind == "boss" then return bossRow(ent) end
	if kind == "orb" then
		local c = Actor.place_now(ent)
		local k = M.from_gmod(c.x, c.y, c.z)
		return { id = ent:EntIndex(), x = k.x, y = k.y, z = k.z, r = ORB_R, h = ORB_R, up = 0, alive = true, kind = "orb", ent = ent }
	end
	local c = ent:LocalToWorld(ent:OBBCenter())
	local k = M.from_gmod(c.x, c.y, c.z)
	local mn, mx = ent:OBBMins(), ent:OBBMaxs()
	local side = math.min(mx.x - mn.x, mx.y - mn.y)
	local hgt = mx.z - mn.z
	local alive
	if kind == "player" then
		alive = not KH2Sora.IsDead(ent)
	elseif SERVER then
		alive = not KH2Sora.IsDead(ent)
	else
		alive = true
	end
	return {
		id = ent:EntIndex(), x = k.x, y = k.y, z = k.z,
		r = side > 0 and Units.u_to_khcm(side * 0.5) or nil,
		h = hgt > 0 and Units.u_to_khcm(hgt * 0.5) or nil,
		alive = alive, kind = kind, ent = ent,
	}
end

-- Friendly to this Sora player (s6, core/friend.lua): never a target. The server asks Disposition (server-only API); the
-- client reads the NW2 bool sv_friend.lua keeps on NPCs near each Sora (false until the first refresh).
function KH2Sora.IsFriendly(ply, ent)
	if not ent:IsNPC() then return false end
	if SERVER then return Friend.is_friend(ent:Disposition(ply)) end
	return ent:GetNW2Bool(Friend.key(ply:EntIndex()), false)
end

-- project decision: a neutral NPC (D_NU) is not a lock / auto target, but IsFriendly stays false so the Keyblade still hits it.
function KH2Sora.IsNeutral(ply, ent)
	if not ent:IsNPC() then return false end
	if SERVER then return Friend.is_neutral(ent:Disposition(ply)) end
	return ent:GetNW2Bool(Friend.nkey(ply:EntIndex()), false)
end

-- project decision (battle mode, core/bstance.lua): is this NPC / NextBot HOSTILE to this Sora (Disposition D_HT)? The
-- server asks Disposition (an NPC's; a NextBot's only if it has one); the client reads the NW2 value sv_friend.lua keeps
-- (Friend.hkey). nil = unknown (a NextBot with no Disposition; an NPC before the first refresh).
function KH2Sora.IsHostile(ply, ent)
	if not IsValid(ent) or not (ent:IsNPC() or (ent.IsNextBot and ent:IsNextBot())) then return nil end
	if SERVER then
		if ent.Disposition == nil then return nil end
		local ok, d = pcall(ent.Disposition, ent, ply)
		if not ok then return nil end
		return Friend.is_hostile(d)
	end
	return ent:GetNW2Var(Friend.hkey(ply:EntIndex()), nil)
end

-- he holds this fighter: attached to him, no target for him (EXE). The others keep their lock (KH2 has one player: ours)
-- (D-BOSS-547) the four new bosses: only the one attached to him; who holds him from afar can be aimed at and locked on to all the time
local function heldBy(ply, ent)
	if ply.GetNW2Int == nil or ply:GetNW2Int("kh2sora_cap", 0) <= 0 then return false end
	return not Actor.swept(ent) or Actor.attached(ent)
end
-- Sephiroth's Shadow Flare orbs (entities/kh2sora_bossorb.lua puts each one in KH2Sora.Orbs): KH2's lock-on, auto target and attacks take them as any enemy (object 2322 is of type 3 and has a
-- target ball: EXE). Nobody's body: not in Bodies(), so nothing pushes or is pushed.
--   KH2Sora.OrbFor(ply, ent) -> bool    ent is one of his fight's orbs, and not hit yet
KH2Sora.Orbs = KH2Sora.Orbs or setmetatable({}, { __mode = "k" })
function KH2Sora.OrbFor(ply, ent)
	if not IsValid(ent) or ent.kh2sora_gone then return false end
	local b = ent:GetBoss()
	return IsValid(b) and KH2Sora.BossOf(ply) == b
end
local function kindOf(ply, ent)
	if ent == ply or not IsValid(ent) then return nil end
	if ent.kh2sora_orb then return KH2Sora.OrbFor(ply, ent) and not heldBy(ply, ent) and "orb" or nil end
	if ent:IsPlayer() then
		-- duel plan task 2: everyone with kh2sora_pvp 1, else only my current duel opponent (server table on the server,
		-- NW2 kh2sora_duel_opp on the client: sh_duel.lua)
		-- (D-BOSS-93: never a friend of my boss fight)
		if cvPvp and cvPvp:GetBool() and not (KH2Sora.BossFriends and KH2Sora.BossFriends(ply, ent)) then return "player" end
		return (KH2Sora.DuelCanHit and KH2Sora.DuelCanHit(ply, ent)) and "player" or nil
	end
	if ent:IsNPC() then
		return (not KH2Sora.IsFriendly(ply, ent) and not KH2Sora.IsNeutral(ply, ent)) and "npc" or nil
	end
	if ent.IsNextBot and ent:IsNextBot() then return "nextbot" end
	if ent.kh2sora_mob then return Actor.lockable(ent) and not KH2Sora.IsDead(ent) and not heldBy(ply, ent) and not KH2Sora.BossOf(ply) and "boss" or nil end -- (an ordinary enemy: everybody's but who is in a boss's fight)
	if Actor.boss(ent) and Actor.lockable(ent) and not heldBy(ply, ent) and KH2Sora.BossBody(ply, ent) then return "boss" end
	return nil
end

-- the body he was locked on to is gone, or cannot be locked on to any more, and the fight has others: the nearest of those within range (D-BOSS-379) -> its id | nil
function KH2Sora.LockNext(ply, was, cands, sora, range)
	if not (IsValid(was) and Actor.boss(was) and not was.kh2sora_mob) or Actor.lockable(was) or heldBy(ply, was) or not KH2Sora.BossBody(ply, was) then return nil end
	return Target.nearest(cands, sora, range, function(c) return c.kind == "boss" and c.ent ~= was end)
end

function KH2Sora.TargetRow(ply, ent)
	local kind = kindOf(ply, ent)
	if kind and KH2Sora.TownWorld and KH2Sora.TownApart(ply, ent) then return nil end -- (as below: his battle stance and a Limit's shots do not mean him either)
	return kind and row(ent, kind) or nil
end

function KH2Sora.LockRange() return BStance.lock_cm(cvStance and cvStance:GetInt()) end

local NONE, NOID = {}, {} -- (only to be read, as every answer of TargetCands)
function KH2Sora.TargetCands(ply, pos, keep_ent)
	-- nobody on the map whom he could take, the usual case with players alone: no distance to work out
	if KH2Sora.NobodyFor(ply) and not IsValid(keep_ent) then return NONE, NOID end
	local boss = KH2Sora.BossOf(ply)
	if boss and not Actor.swept(boss) then boss = nil end -- (D-BOSS-672: one of the four new ones is a candidate from any distance)
	local rad = Units.khcm_to_u(math.max(KH2Sora.LockRange()) + CAND_MARGIN)
	local may = KH2Sora.MayTarget(ply, pos, rad)
	local cands, byId = {}, {}
	if #may == 0 and not boss and not IsValid(keep_ent) and next(KH2Sora.Orbs) == nil then return cands, byId end
	local function add(ent)
		local kind = kindOf(ply, ent)
		if kind and KH2Sora.TownWorld and KH2Sora.TownApart(ply, ent) then return end -- (Twilight Town: in another area, not to be seen from here)
		if kind and not byId[ent:EntIndex()] then
			local c = row(ent, kind)
			cands[#cands + 1] = c
			byId[c.id] = ent
		end
	end
	for i = 1, #may do add(may[i]) end
	for orb in pairs(KH2Sora.Orbs) do if IsValid(orb) and pos:DistToSqr(orb:GetPos()) <= rad * rad then add(orb) end end
	if IsValid(keep_ent) then add(keep_ent) end
	if boss then add(boss) end
	-- FindInSphere's order is not guaranteed to match between client and server: sort by id so ties pick the same
	table.sort(cands, function(a, b) return a.id < b.id end)
	return cands, byId
end

function KH2Sora.TargetAim(c, sora)
	local dx, dz = c.x - sora.x, c.z - sora.z
	return {
		dx = dx, dz = dz, dist = math.sqrt(dx * dx + dz * dz),
		dy = c.y - (sora.y + P("soraPartUp")),
		radius = c.r or P("tgtR"),
		leap = c.kind == "boss" and IsValid(c.ent) and Actor.swept(c.ent), -- one of the four new bosses (core/attack.lua start_air, D-BOSS-548)
	}
end

-- who of the engine's sphere may be a target of his: another player only counts with kh2sora_pvp 1 or as my duel opponent (kindOf). The engine's list is long (172
-- entities round eight players with their weapons on gm_construct, 8 us and a table of that size), so it is asked only when somebody's body lies across the
-- edge: a solid body wholly inside is in it, one far outside is not (sizes and middles of the box, wherever it is moved to from his place). (No order: who asks sorts, or takes the nearest.)
local function foesOf(ply) return cvPvp and cvPvp:GetBool() or KH2Sora.DuelOpp == nil or KH2Sora.DuelOpp(ply) ~= nil end
function KH2Sora.NobodyFor(ply)
	local _, others = KH2Sora.Bodies()
	return #others == 0 and not foesOf(ply)
end
local INSIDE = 8 -- u
function KH2Sora.MayTarget(ply, pos, rad)
	local players, others = KH2Sora.Bodies()
	local foes = foesOf(ply)
	local out, n = {}, 0
	for k = 1, foes and 2 or 1 do
		local list = k == 1 and others or players
		for i = 1, #list do
			local e = list[i]
			if e ~= ply and IsValid(e) then
				local d, size = pos:DistToSqr(e:WorldSpaceCenter()), e:BoundingRadius() -- (his box's middle and half its diagonal: a boss's box may be far off his place)
				if d <= (rad + size + FAR) ^ 2 then
					local r = rad - size - INSIDE
					if not (r > 0 and d <= r * r and e:IsSolid() and (SERVER or not e:IsDormant())) then return KH2Sora.SphereBodies(pos, rad, foes) end
					n = n + 1
					out[n] = e
				end
			end
		end
	end
	return out
end
function KH2Sora.SphereBodies(pos, rad, foes)
	local out, n, all = {}, 0, ents.FindInSphere(pos, rad)
	for i = 1, #all do
		local k = known[all[i]]
		if k ~= false and (foes or k ~= "player") then n = n + 1 out[n] = all[i] end
	end
	return out
end

local MASK = MASK_PLAYERSOLID
local function hull(ply, s, e)
	local mins, maxs = ply:GetHull()
	return util.TraceHull({ start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK, filter = KH2Sora.NotTown(ply, ply),
		collisiongroup = COLLISION_GROUP_PLAYER_MOVEMENT })
end

function KH2Sora.EdgeAhead(ply, pos, yaw)
	local len = Units.khcm_to_u(P("atkEdgeProbe"))
	local f = Angle(0, M.gmod_yaw(yaw), 0):Forward() -- the facing, GMod axes (unit)
	local gx, gy, gz = f.x, f.y, 0
	local under = hull(ply, pos, pos - Vector(0, 0, Params.moveGroundProbe.value))
	if under.Hit and not under.StartSolid and under.HitNormal.z >= Params.moveFloorNz.value then
		local h = under.HitNormal
		gx, gy, gz = M.on_floor(gx, gy, h.x, h.y, h.z) -- the ground plane, length kept
	end
	local tr = hull(ply, pos, pos + Vector(gx, gy, gz) * len)
	if tr.StartSolid then return false end
	local e = tr.HitPos
	local fl = hull(ply, e, e - Vector(0, 0, Units.khcm_to_u(P("edgeDrop"))))
	return not (fl.Hit and not fl.StartSolid)
end
