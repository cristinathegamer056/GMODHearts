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
	return { id = ent:EntIndex(), x = k.x, y = k.y, z = k.z, r = t.r, h = t.h, alive = true, kind = "boss", ent = ent,
		noauto = not Actor.auto(ent) or nil }
end

local function row(ent, kind)
	if kind == "boss" then return bossRow(ent) end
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
local function heldBy(ply) return ply.GetNW2Int ~= nil and ply:GetNW2Int("kh2sora_cap", 0) > 0 end
local function kindOf(ply, ent)
	if ent == ply or not IsValid(ent) then return nil end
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
	if Actor.boss(ent) and Actor.lockable(ent) and KH2Sora.BossOf(ply) == ent and not heldBy(ply) then return "boss" end
	return nil
end

function KH2Sora.TargetRow(ply, ent)
	local kind = kindOf(ply, ent)
	return kind and row(ent, kind) or nil
end

function KH2Sora.LockRange() return BStance.lock_cm(cvStance and cvStance:GetInt()) end

function KH2Sora.TargetCands(ply, pos, keep_ent)
	local rad = Units.khcm_to_u(math.max(KH2Sora.LockRange()) + CAND_MARGIN)
	local cands, byId = {}, {}
	local function add(ent)
		local kind = kindOf(ply, ent)
		if kind and not byId[ent:EntIndex()] then
			local c = row(ent, kind)
			cands[#cands + 1] = c
			byId[c.id] = ent
		end
	end
	for _, ent in ipairs(ents.FindInSphere(pos, rad)) do add(ent) end
	if IsValid(keep_ent) then add(keep_ent) end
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
	}
end

local MASK = MASK_PLAYERSOLID
local function hull(ply, s, e)
	local mins, maxs = ply:GetHull()
	return util.TraceHull({ start = s, endpos = e, mins = mins, maxs = maxs, mask = MASK, filter = ply,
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
