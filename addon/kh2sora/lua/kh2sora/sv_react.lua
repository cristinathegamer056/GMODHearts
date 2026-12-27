-- KH2 reactions of the things Sora's Keyblade hits (phase 3 task 9), server. Called by sv_combat.lua per hit; nothing runs
-- unless a hit started something (kh2sora_feature_combat 1). Paths: core/react.lua via core/strike.lua (KH cm per 2-GFR step).
--   KH2Sora.ReactStart(ply, ent, kind, plan, row, dir) -> label (push | blow | none | killed)
--     kind (React.kind): npc / nextbot / player -> a per-tick driver moves the entity along React.push_path /
--       blow_path (Strike.drive_take: one 2-GFR step per 1/30 s, Sora's own pace), along dir (Sora -> target, ground
--       plane, unit GMod vector). Mover: push = step up by STEP_UP, hull trace along the move, snap down (STEP_UP + SNAP);
--       blow = one hull trace of the move (up and out); a wall (a non-floor hit) stops the horizontal part for the rest of
--       the path, a floor hit while coming down ends a blow (Ref 8.8 lands on flat ground: GMod floors vary). After the
--       path the entity's own physics / AI go on (an NPC in the air falls by itself). The driver keeps its own path
--       position (start + the path steps, traced) and SetPos'es it: the engine's position between steps is never used.
--       NPCs are held with MOVETYPE_NONE while it runs (their gravity / ground snap / walking would bend the path),
--       restored at the end (GUESS); MOVETYPE_NONE does not stop the NPC's AI walking it, so with
--       kh2sora_feature_aircombo its route is also dropped every tick (aircombo1 task 5, holdAI). Hull = the entity's OBB, mask
--       MASK_NPCSOLID (players MASK_PLAYERSOLID). GUESS: KH2 enemies run the same push / blow code as Sora (Ref 9) but
--       GMod NPCs have no KH2 G / fall cap (Sora's are used) and no ledge stop.
--       NextBots: SetPos like NPCs; when the NextBot's own locomotion put it back (it is not where we set it the tick
--       before), the driver switches to loco:SetVelocity of the step's move (GUESS).
--     prop -> phys:AddVelocity(dir x the path's first-step speed + up x its vertical speed) (GUESS: no KH2 rule for
--       physics objects), once.
--     sora (pvp, another Sora) -> KH2Sora.QueueHit(ent, {react, ks1, ks2}, dir): the exact KH2 hit on his own Loco (after
--       sv_hurt.lua's generic mapping of the same DamageInfo, so this one wins: the hit queue keeps the newest).
--     catch (React.plan of class 5, KH2's TORNADO: EXE; master review I2): npc / nextbot / player
--       are drawn to the attacker's position and whirled round it (React.catch_vel from WorldSpaceCenter to his step
--       position: GUESS, KH2 measures from the victim's first body shape), hull traces with slides along what it
--       meets (React.catch_move, GUESS), while src's attack window is open (KH2Sora.AttackLive); then 0 .. catchPop cm/GFR straight
--       up and a fall (EXE). Another hit of the same attack rolls a new hold radius. prop: the first pull step
--       as one AddVelocity (GUESS). sora: Loco.hit (flinch, no push; he is not drawn in: our notes).
--       Round 3: the catch also ends when his commands stop (F1), at once when a player may no longer be hit (F4: duel over,
--       PvP off) or gets into a vehicle / is parented; parented things and players in vehicles are never caught (F5: label
--       none, damage only), nor an NPC held by a physgun (picked up in mid-catch: let go at once, with the movetype from before
--       the catch), nor one that has MOVETYPE_NONE and stands on nothing (ceiling turrets, NPCs frozen in the air: they stay
--       where they are); an NPC on the ground that had MOVETYPE_NONE before falls to the floor under it first (F3: nothing else would).
--     A game saved while an NPC is held: the engine saves its MOVETYPE_NONE and its Lua table, the driver is gone after the load.
--       ent.kh2sora_holdmt = its own move type (kh2sora_holdfall: caught, and never falls by itself) is in that table, and the
--       "Restored" / "InitPostEntity" hooks give it back. Whatever else holds an NPC sets the same field.
--     A living target the hit killed: no driver (GMod's death; sv_combat's damage force came from the reaction, GUESS).
-- Log (kh2sora_debug_combat 1): kh2sora: REACT end ent=%s kind=%s steps=%d moved=%.1f wall=%d vel=%d
--   moved = horizontal KH cm from where the driver started (Task 10 measures the push with it).
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Strike = need("kh2sora/core/strike.lua")
local Units = need("kh2sora/core/units.lua")
local Params = need("kh2sora/core/params.lua")
local React = need("kh2sora/core/react.lua")
local M = need("kh2sora/core/movemath.lua")

local STEP_UP = 18 -- u: a pushed NPC climbs a step this high (GUESS: Source's player / NPC step size)
local SNAP = 2 -- u past STEP_UP still counts as the floor under it (as sh_move's moveSnapExtra idea: GUESS)
local NEXTBOT_DRIFT = 2 -- u: a NextBot this far from where we set it = its locomotion overrode SetPos
local FLOOR_NZ = Params.moveFloorNz.value
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND
local UP = Vector(0, 0, 1)

local drives = {} -- ent -> driver
local cvDebug -- sv_combat.lua creates kh2sora_debug_combat
local function debug()
	cvDebug = cvDebug or GetConVar("kh2sora_debug_combat")
	return cvDebug and cvDebug:GetBool()
end

local function living(kind) return kind == "npc" or kind == "nextbot" or kind == "player" or kind == "sora" end

-- aircombo1 task 5 (G3, kh2sora_feature_aircombo): MOVETYPE_NONE does not hold an NPC still: its AI navigator moves it
-- by itself on every NPC think (measured: a hit neutral citizen runs, schedule 68, run_all, 14-17 u per think, about
-- every 6-7 ticks, while held). Sora's mover traced that place, then this driver's SetPos put the NPC back on its path,
-- inside his hull (its trace ignores him, row 27 b): the air swing stuck in the NPC. With the feature the held NPC's
-- route is dropped every tick, so only the reaction moves it (KH2: an enemy in a reaction does not walk, GUESS).
-- StopMoving on an NPC that had a route also gives it back MOVETYPE_STEP (measured: a held citizen read mt=3 in the
-- "MOVE push" lines after it, drifting 1-7 u off the path), so the hold is put back after it.
local cvAirCombo
local function airComboOn()
	cvAirCombo = cvAirCombo or GetConVar("kh2sora_feature_aircombo")
	return cvAirCombo and cvAirCombo:GetBool() or false
end
local function holdAI(ent, force) -- force: a catch always (master review I2)
	if not ((force or airComboOn()) and ent:IsNPC()) then return end
	ent:StopMoving()
	if ent:GetMoveType() ~= MOVETYPE_NONE then ent:SetMoveType(MOVETYPE_NONE) end
end
local DRIFT_LOG = 1 -- u: a held NPC this far from where the driver put it was moved by something else (debug line)

-- a catch's pull on ent standing at pos (u): KH cm per GFR as a GMod vector in u
local function placeOf(by)
	local to = by.GetStepPos and by:GetStepPos() or by:GetPos()
	if to:DistToSqr(by:GetPos()) > 128 * 128 then to = by:GetPos() end -- no fresh step position (just spawned)
	return to
end
local function catchVel(ent, pos, by, hold, swirl)
	local from = pos + (ent:WorldSpaceCenter() - ent:GetPos())
	local d = placeOf(by) - from
	local k = M.from_gmod(d.x, d.y, d.z)
	local x, y, z = React.catch_vel(k.x, k.y, k.z, hold, swirl)
	local gx, gy, gz = M.to_gmod({ x = x, y = y, z = z })
	return Vector(gx, gy, gz)
end

local function release(ent, dr)
	if dr.mt and IsValid(ent) then
		ent:SetMoveType(dr.mt)
		ent:SetNW2Bool("kh2sora_held", false)
		ent.kh2sora_holdmt, ent.kh2sora_holdfall = nil, nil
	end
end

-- an NPC players hold with their physguns: ent.kh2sora_phys = { by = { [player] = true }, mt = its movetype before the catch it was
-- taken out of } (set at the pickup below; asked again here, a drop may never be told: he left, died, changed weapon)
local function physBy(h)
	for p in pairs(h.by or {}) do -- (none: a record in a save made before 2026-12-15)
		local w = IsValid(p) and p:Alive() and p:GetActiveWeapon() or nil
		if IsValid(w) and w:GetClass() == "weapon_physgun" then return true end
		h.by[p] = nil
	end
	return false
end
local function physgunned(ent)
	local h = ent.kh2sora_phys
	if not h then return false end
	if physBy(h) then return true end
	ent.kh2sora_phys = nil
	return false
end

-- round 3 F5: moved by what it is attached to, never by a catch
local function attached(ent)
	return IsValid(ent:GetParent()) or (ent:IsPlayer() and ent:InVehicle()) or physgunned(ent)
end

-- nothing to stand on under an NPC that does not fall by itself. The hull is 1 u smaller all round, so touching a wall or
-- the ceiling is not "inside"; inside all the same (sunk in the floor a bit): a line down from its middle decides
local FLOOR_NEAR = 4 -- u (GUESS)
local function aloft(ent)
	local p, mn, mx, one = ent:GetPos(), ent:OBBMins(), ent:OBBMaxs(), Vector(1, 1, 1)
	local tr = util.TraceHull({ start = p, endpos = p - UP * (1 + FLOOR_NEAR), mins = mn + one, maxs = mx - one, filter = ent,
		mask = MASK_NPCSOLID })
	if tr.StartSolid then
		local c = ent:WorldSpaceCenter()
		tr = util.TraceLine({ start = c, endpos = Vector(c.x, c.y, p.z + mn.z - FLOOR_NEAR), filter = ent, mask = MASK_NPCSOLID })
	end
	return not tr.Hit
end

function KH2Sora.ReactStart(ply, ent, kind, plan, row, dir, src)
	local label = plan and plan.kind or "none"
	if kind == "boss" then -- plan 2 Task 7: a boss reacts by his own script (sv_boss.lua), never pushed
		if ent.kh2sora_mob and plan and plan.kind == "catch" and src then -- (an ordinary enemy whirls round him in KH2's own way, while his attack is there)
			KH2Sora.MobCatch(ent, row, plan.swirl, function() return IsValid(ply) and KH2Sora.AttackLive(ply, src.swing, src.stop) and placeOf(ply) or nil end)
		end
		return "boss"
	end
	if living(kind) then
		if KH2Sora.IsDead(ent) then
			local dr = drives[ent]
			drives[ent] = nil
			if dr then release(ent, dr) end -- round 3 F2: a held NPC's body gets its movetype back
			return "killed"
		end
		if KH2Sora.MagnetHeld and KH2Sora.MagnetHeld(ent) then return "held" end -- magic 2: Magnet moves it (sv_magnet.lua)
	end
	-- duel plan task 2 (spec 7a): a player's reaction only while he may still be hit (pvp or my duel opponent); a duel
	-- that ended meanwhile gives no new reaction (a running push / blow driver still finishes: it was legal when hit)
	if (kind == "sora" or kind == "player") and KH2Sora.CanHitPlayer and not KH2Sora.CanHitPlayer(ply, ent) then
		return "none"
	end
	if kind == "sora" then
		KH2Sora.QueueHit(ent, { react = row.react or 0, ks1 = row.ks1 or 0, ks2 = row.ks2 or 0 }, dir.x, dir.y)
		return label
	end
	if not plan then return label end
	if plan.kind == "catch" and attached(ent) then return "none" end
	if kind == "prop" then
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then
			phys:Wake()
			if plan.kind == "catch" then
				phys:AddVelocity(catchVel(ent, ent:GetPos(), ply, React.catch_hold(plan, math.random()), plan.swirl) * GFR_S)
				return label
			end
			local h, v = Strike.first_speed(plan)
			phys:AddVelocity((dir * Units.khcm_to_u(h) + UP * Units.khcm_to_u(v)) * GFR_S)
		end
		return label
	end
	if plan.kind == "catch" and not src then return "none" end
	local old = drives[ent]
	-- judged once, before the first reaction moves it
	local air = old and old.air or not old and kind == "npc" and ent:GetMoveType() == MOVETYPE_NONE and aloft(ent) or false
	if plan.kind == "catch" and air then return "none" end
	local d = Strike.drive_new(plan, math.random())
	if d then
		-- a new hit replaces a running reaction (Loco.hit does the same for Sora); keep the movetype held by the old one
		local p = ent:GetPos()
		local dr = { d = d, dir = Vector(dir.x, dir.y, 0), kind = kind, start = p, pos = p, steps = 0,
			wall = false, vel = false, set = nil, mt = old and old.mt or nil, by = ply,
			src = src, caught = plan.kind == "catch" or (old and old.caught) or false, air = air }
		-- an NPC's own MOVETYPE_STEP gravity / ground snap / walking would pull it off the path between the 2-GFR steps:
		-- hold it with MOVETYPE_NONE while the driver runs, restored at the end (GUESS: KH2 enemies are not moved by
		-- anything else during a reaction)
		if kind == "npc" and not dr.mt then
			dr.mt = ent:GetMoveType()
			ent:SetMoveType(MOVETYPE_NONE)
			ent:SetNW2Bool("kh2sora_held", true) -- P2 (sh_move pushBody): a held reacting NPC is still pushable
		end
		if dr.mt then ent.kh2sora_holdmt, ent.kh2sora_holdfall = dr.mt, dr.caught and dr.mt == MOVETYPE_NONE or nil end
		if dr.mt then holdAI(ent, d.kind == "catch") end -- aircombo1 task 5: and its AI does not walk it off (above holdAI)
		drives[ent] = dr
	end
	return label
end

-- T10 fix 1 (our notes, GUESS): the Sora who hit it (dr.by) never blocks the pushed actor's path: an air
-- swing ends in contact with the target, and the push / blow away from him read wall=1, moved=0 (his hull was in the way)
-- skip = more entities to ignore (the keys of a table; React.catch_move), nil = none
local function trace(ent, s, e, by, skip)
	local mn, mx = ent:OBBMins(), ent:OBBMaxs()
	local filter = IsValid(by) and { ent, by } or { ent }
	for o in pairs(skip or {}) do filter[#filter + 1] = o end
	return util.TraceHull({ start = s, endpos = e, mins = mn, maxs = mx, filter = KH2Sora.NotTown(ent, filter),
		mask = ent:IsPlayer() and MASK_PLAYERSOLID or MASK_NPCSOLID })
end

local Actor = include("kh2sora/core/actor.lua")
-- a body held in a catch or by Magnet (sv_magnet.lua) at pos moved by d (u), sliding along what it meets (React.catch_move) -> its new place
function KH2Sora.ReactCatchMove(ent, pos, d, by)
	return Vector(React.catch_move(function(a, b, skip)
		local tr = trace(ent, Vector(a[1], a[2], a[3]), Vector(b[1], b[2], b[3]), by, skip)
		local p, n, who = tr.HitPos, tr.HitNormal, tr.Entity
		-- only out of another actor: a door, lift, brush or prop he starts in holds him like the world (review I1)
		if not (IsValid(who) and Actor.is(who)) then who = nil end
		return p.x, p.y, p.z, tr.Fraction, n.x, n.y, n.z, tr.StartSolid, who
	end, { pos.x, pos.y, pos.z }, { d.x, d.y, d.z }))
end
KH2Sora.ReactAttached = attached -- (Magnet: the same rule)
-- the move type an entity had before the reaction that holds it now; nil = none does
function KH2Sora.ReactType(ent)
	local dr = drives[ent]
	return dr and dr.mt or nil
end

-- one path step {h, v} (KH cm) from the driver's own path position dr.pos (never the engine's) -> dr.pos moved;
-- true when a blow landed on a real floor along the path
local function moveOnce(ent, dr, m)
	local pos = dr.pos
	if dr.d.kind == "catch" then
		local d = catchVel(ent, pos, dr.by, dr.d.hold, dr.d.swirl) * Params.physStep.value
		dr.pos = KH2Sora.ReactCatchMove(ent, pos, d, dr.by)
		return false
	end
	local hz = dr.wall and 0 or Units.khcm_to_u(m.h)
	local dz = Units.khcm_to_u(m.v)
	local d = dr.dir * hz
	if dr.d.kind == "push" then
		if hz == 0 then return false end
		local up = trace(ent, pos, pos + UP * STEP_UP, dr.by)
		local fw = trace(ent, up.HitPos, up.HitPos + d, dr.by)
		if fw.Fraction < 1 then dr.wall = true end
		local dn = trace(ent, fw.HitPos, fw.HitPos - UP * (up.HitPos.z - pos.z + STEP_UP + SNAP), dr.by)
		if dn.Hit and not dn.StartSolid then
			dr.pos = dn.HitPos
		else
			dr.pos = Vector(fw.HitPos.x, fw.HitPos.y, pos.z) -- no floor in reach: it falls by itself after the path
		end
		return false
	end
	local tr = trace(ent, pos, pos + d + UP * dz, dr.by)
	dr.pos = tr.HitPos
	if tr.Fraction < 1 then
		if tr.HitNormal.z >= FLOOR_NZ then
			if dz <= 0 then return true end
		else
			dr.wall = true
		end
	end
	return false
end

-- round 3 F3: how far (KH cm) a caught NPC that never falls by itself (MOVETYPE_NONE before) is above the floor; else 0
local FLOOR_REACH = 16384 -- u: straight down, farther than any map is high
local function floorGap(ent, dr)
	if not dr.caught or dr.mt ~= MOVETYPE_NONE then return 0 end
	local tr = trace(ent, dr.pos, dr.pos - UP * FLOOR_REACH, dr.by)
	if not tr.Hit or tr.StartSolid then return 0 end
	return Units.u_to_khcm(dr.pos.z - tr.HitPos.z)
end

-- magic 2 (sv_magnet.lua): a running reaction ends here and now, the target has its own move type again
function KH2Sora.ReactStop(ent)
	local dr = drives[ent]
	if not dr then return end
	drives[ent] = nil
	release(ent, dr)
end

local function finish(ent, dr)
	drives[ent] = nil
	release(ent, dr)
	if debug() and IsValid(ent) then
		local p = ent:GetPos() - dr.start
		KH2Sora.Log("REACT end ent=%s kind=%s steps=%d moved=%.1f wall=%d vel=%d", tostring(ent), dr.d.kind, dr.steps,
			Units.u_to_khcm(p:Length2D()), dr.wall and 1 or 0, dr.vel and 1 or 0)
	end
end

hook.Add("Tick", "kh2sora_react", function()
	if next(drives) == nil then return end
	local dt = engine.TickInterval()
	for ent, dr in pairs(drives) do
		if not IsValid(ent) or KH2Sora.IsDead(ent) then
			drives[ent] = nil
			release(ent, dr)
		else
			if dr.set and not dr.vel and ent:IsNextBot() and ent:GetPos():DistToSqr(dr.set) > NEXTBOT_DRIFT * NEXTBOT_DRIFT then
				dr.vel = true
			end
			if dr.mt then
				-- aircombo1 task 5: a held NPC moved since the driver last put it (its AI; debug line: G3's evidence).
				-- Only with kh2sora_feature_aircombo (final review fix 2: feature 0 logs exactly as main)
				if debug() and airComboOn() then
					local q = ent:GetPos()
					local dd = (q - dr.pos):Length2D()
					if dd > DRIFT_LOG then
						KH2Sora.Log("REACT drift ent=%s d=%.1f pos=%.1f,%.1f,%.1f path=%.1f,%.1f,%.1f seq=%s mt=%d", tostring(ent),
							dd, q.x, q.y, q.z, dr.pos.x, dr.pos.y, dr.pos.z, ent:GetSequenceName(ent:GetSequence()),
							ent:GetMoveType())
					end
				end
				holdAI(ent, dr.d.kind == "catch")
			end
			local free = false -- round 3 F4 / F5: let go at once
			if dr.d.kind == "catch" and not KH2Sora.AttackLive(dr.by, dr.src.swing, dr.src.stop) then
				-- the attack is over: let go, a small random pop up and the fall
				if debug() then KH2Sora.Log("REACT catch end ent=%s steps=%d", tostring(ent), dr.steps) end
				dr.d = Strike.drive_new({ kind = "blow", up = math.random() * Params.catchPop.value, out = 0,
					drop = floorGap(ent, dr) })
			elseif dr.d.kind == "catch" then
				free = attached(ent) or (dr.kind == "player" and not KH2Sora.CanHitPlayer(dr.by, ent))
			end
			local moves = free and {} or Strike.drive_take(dr.d, dt)
			local landed = false
			local p0 = dr.pos
			for _, m in ipairs(moves) do
				dr.steps = dr.steps + 1
				if moveOnce(ent, dr, m) then landed = true break end
			end
			if #moves > 0 then
				if dr.vel and ent.loco then
					ent.loco:SetVelocity((dr.pos - p0) / (#moves * Params.physStep.value / GFR_S))
				else
					ent:SetPos(dr.pos)
					dr.set = dr.pos
				end
			end
			if (landed or dr.d.done) and not dr.fell then -- F3: a blow that took over from a catch may end in the air
				local gap = floorGap(ent, dr)
				if gap > 1 then
					dr.fell, landed = true, false
					dr.d = Strike.drive_new({ kind = "blow", up = 0, out = 0, drop = gap })
				end
			end
			if free or landed or dr.d.done then finish(ent, dr) end
		end
	end
end)

-- P2 (kh2sora_feature_actorpush, sh_move.lua shove): a reacting NPC is still pushed by a Sora's body (KH2 adds the push
-- to that actor's move, +0xa48, EXE): its share d (u) goes onto the reaction's own path position, as a
-- path step (never into a wall). -> true when a reaction driver took it
function KH2Sora.ReactShove(ent, d, pusher)
	local dr = drives[ent]
	if not dr then return KH2Sora.MagnetShove and KH2Sora.MagnetShove(ent, d, pusher) or false end
	-- (review-pushout M4: the pushing Sora is filtered too, not only the one who hit it: the trace starts inside him)
	local mn, mx = ent:OBBMins(), ent:OBBMaxs()
	local filt = { ent }
	if IsValid(dr.by) then filt[#filt + 1] = dr.by end
	if IsValid(pusher) then filt[#filt + 1] = pusher end
	dr.pos = util.TraceHull({ start = dr.pos, endpos = dr.pos + d, mins = mn, maxs = mx, filter = filt,
		mask = MASK_NPCSOLID }).HitPos
	if not dr.vel then
		ent:SetPos(dr.pos)
		dr.set = dr.pos
	end
	return true
end

-- the physgun and a catch (attached / physgunned above)
hook.Add("OnPhysgunPickup", "kh2sora_react", function(ply, ent)
	if not IsValid(ent) or not (ent:IsNPC() or ent:IsNextBot()) then return end
	local dr = drives[ent]
	local mag = KH2Sora.MagnetGrab and KH2Sora.MagnetGrab(ent) -- magic 2: out of a Magnet, the same way
	local h = ent.kh2sora_phys
	if not h or not h.by then h = { by = {} } end -- (a second player takes it too: what the first pickup knew stays)
	h.by[ply] = true
	h.mt = dr and dr.caught and dr.mt or mag or h.mt
	ent.kh2sora_phys = h
	if dr and dr.caught then finish(ent, dr) end
end)
hook.Add("OnPhysgunFreeze", "kh2sora_react", function(_, _, ent)
	if IsValid(ent) and ent.kh2sora_phys then ent.kh2sora_phys.mt = nil end -- frozen on purpose: it stays so
end)
hook.Add("PhysgunDrop", "kh2sora_react", function(ply, ent)
	local h = IsValid(ent) and ent.kh2sora_phys
	if not h or not h.by or not h.by[ply] then return end
	h.by[ply] = nil
	if physBy(h) then return end -- somebody else still holds it
	ent.kh2sora_phys = nil
	-- should the engine give back the movetype it found at the pickup (the catch's MOVETYPE_NONE): the one from before (GUESS)
	if not h.mt or h.mt == MOVETYPE_NONE then return end
	timer.Simple(0, function()
		if not IsValid(ent) or drives[ent] or ent.kh2sora_phys or (KH2Sora.MagnetHeld and KH2Sora.MagnetHeld(ent)) then return end
		if ent:GetMoveType() == MOVETYPE_NONE then ent:SetMoveType(h.mt) end
	end)
end)

-- a saved game was loaded, or a map change with a landmark carried them over ("Restored" does not run in the new map): no driver holds these
-- any more (header). A tick later: at the hook the props and brushes under them may not be restored yet
local function giveBack()
	for _, ent in ipairs(ents.GetAll()) do
		local mt = ent.kh2sora_holdmt
		if mt ~= nil and not drives[ent] then
			if ent:GetMoveType() == MOVETYPE_NONE then
				local gap = ent.kh2sora_holdfall and floorGap(ent, { caught = true, mt = mt, pos = ent:GetPos() }) or 0
				if gap > 0 then ent:SetPos(ent:GetPos() - UP * Units.khcm_to_u(gap)) end
				ent:SetMoveType(mt)
			end
			ent:SetNW2Bool("kh2sora_held", false)
			ent.kh2sora_holdmt, ent.kh2sora_holdfall = nil, nil
			KH2Sora.Log("REACT restored ent=%s mt=%d", tostring(ent), mt)
		end
	end
end
for _, h in ipairs({ "Restored", "InitPostEntity" }) do
	hook.Add(h, "kh2sora_react", function() timer.Simple(0, giveBack) end)
end

-- feature switched off: stop every reaction (movetypes given back)
cvars.AddChangeCallback("kh2sora_feature_combat", function(_, _, new)
	if tonumber(new) == 1 then return end
	for ent, dr in pairs(drives) do
		local gap = IsValid(ent) and floorGap(ent, dr) or 0 -- round 3 F3
		if gap > 0 then ent:SetPos(dr.pos - UP * Units.khcm_to_u(gap)) end
		release(ent, dr)
	end
	drives = {}
end, "kh2sora_react")
