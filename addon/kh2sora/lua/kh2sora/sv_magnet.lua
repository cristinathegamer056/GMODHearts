-- Magnet on GMod's targets (magic 2 task 4), server: who is held, where a held NPC goes, when it is free again. Rules: core/magnet.lua,
-- the spell itself: core/spells.lua + sv_magic.lua, which calls this file. Nothing runs, is written or logged without a Magnet
-- (kh2sora_feature_magic 1 and kh2sora_feature_magic2 1).
--   KH2Sora.MagnetCatch(ply, o, ent, kind, row) -> "pull" | "prop" | "still" | "skip" | nil    before the hit. "skip": no hit either (a vehicle, a prop
--       that a player carries, stands on (other props between them too) or sits on, anything welded to one: review of 92651e3). "still":
--       the hit, no pull: prop protection (CPPI) says the caster may not move it. "pull": a walking NPC up to magnetMaxHull is held
--       from now on (its move type away, sv_react.lua's running reaction ended, its AI stopped every tick); "prop": it gets pushes. nil =
--       only the hit (players: project decision 3; NextBots, big, flying, scripted, held ones)
--   KH2Sora.MagnetDrop(o, ent)        the hit did not take or killed it: not held by o
--   KH2Sora.MagnetPull(ply, o, gfr)   gfr whole GFR of pull went by: every target of o one path step each, measured from the middle of its body,
--       swept with its hull by Master's catch (KH2Sora.ReactCatchMove: world, doors, props, other bodies); props every PROP_GFR
--   KH2Sora.MagnetEnd(o, why)         o pulls no more (done, its caster gone, feature off): its targets are free, unless another one holds them
--   KH2Sora.MagnetHeld(ent) -> bool   sv_react.lua: no push / blow on a held target ; KH2Sora.MagnetShove(ent, d, by) -> bool (a body push)
--   KH2Sora.MagnetGrab(ent) -> mt | nil    the physgun takes it (sv_react.lua's hook): free at once, mt = its own move type for the drop
--   KH2Sora.MagnetSpares(ent, dmg) -> bool   damage by a prop that Magnet pulls, or pulled less than magnetPropSafe ago, to a player (or his
--       vehicle) whom its caster may not hurt, or to the caster: none (sv_hurt.lua asks first; the hook below for everybody else)
--   An engine save in mid-hold keeps MOVETYPE_NONE: ent.kh2sora_holdmt is saved with the entity, sv_react.lua's "Restored" hook gives the move type back.
--   The caught target's own place is its root (GUESS-light: KH2 moves the actor), an NPC's own state comes back as it was; it then falls by
--   itself, as KH2's ground types (EXE). A net: no pull for LOST seconds = free, whatever happened to the spell.
-- Logs: kh2sora: MAGNET hold ent=%s owner=%d serial=%d r=%.0f | MAGNET free ent=%s why=done|owner|off|removed|killed|lost|grabbed|attached|script
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Magnet = need("kh2sora/core/magnet.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local Params = need("kh2sora/core/params.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND

local PROP_GFR, PROP_PART = 6, 0.5 -- a prop: every 0.1 s half of the way to KH2's pull speed (GUESS: KH2 has no such objects)
local LOST = 0.5 -- s (ours)
local pulled = {} -- pulled[prop] = { ply, till }
local book, held = Magnet.book_new(), {} -- held[ent] = { h, pos (Vector), mt, at (time of the last pull) }

local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end

-- KH2's held enemies do nothing; GMod's AI would walk and strike: no route, the move type again (StopMoving gives it back, sv_react.lua
-- holdAI) and the stagger schedule, which ends by itself (GUESS)
local function still(ent)
	ent:StopMoving()
	if ent:GetMoveType() ~= MOVETYPE_NONE then ent:SetMoveType(MOVETYPE_NONE) end
	if SCHED_FLINCH_PHYSICS and not ent:IsCurrentSchedule(SCHED_FLINCH_PHYSICS) then ent:SetSchedule(SCHED_FLINCH_PHYSICS) end
end

local function scripted(ent) return NPC_STATE_SCRIPT ~= nil and ent.GetNPCState ~= nil and ent:GetNPCState() == NPC_STATE_SCRIPT end

-- the pull goes through the caster (KH2's actors do not stop it), so a target can be in him, or he in it, when it is let go: then it
-- goes to the nearest free place beside him first (ours). None free: it stays, sv_react.lua and the mover know bodies that overlap
local function inside(ent, pos, p)
	local d = pos - p:GetPos()
	local a0, a1, b0, b1 = ent:OBBMins(), ent:OBBMaxs(), p:OBBMins(), p:OBBMaxs()
	return d.x + a1.x > b0.x and d.x + a0.x < b1.x and d.y + a1.y > b0.y and d.y + a0.y < b1.y and d.z + a1.z > b0.z and d.z + a0.z < b1.z
end
local function apart(ent)
	for _, p in ipairs(player.GetAll()) do
		local pos = ent:GetPos()
		if p:Alive() and inside(ent, pos, p) then
			local d = pos - p:GetPos()
			local away = math.atan2(d.y, d.x)
			local rx = (ent:OBBMaxs().x - ent:OBBMins().x + p:OBBMaxs().x - p:OBBMins().x) * 0.5 + 1
			local ry = (ent:OBBMaxs().y - ent:OBBMins().y + p:OBBMaxs().y - p:OBBMins().y) * 0.5 + 1
			for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
				local c, s = math.cos(away + math.rad(turn)), math.sin(away + math.rad(turn))
				-- the way out of his box along (c, s)
				local tx = math.abs(c) > 1e-3 and ((c > 0 and rx or -rx) - d.x) / c or math.huge
				local ty = math.abs(s) > 1e-3 and ((s > 0 and ry or -ry) - d.y) / s or math.huge
				local n = math.min(tx, ty)
				local to = KH2Sora.ReactCatchMove(ent, pos, Vector(c * n, s * n, 0), p)
				if not inside(ent, to, p) then
					ent:SetPos(to)
					break
				end
			end
		end
	end
end

local function free(ent, mt, why)
	held[ent] = nil
	if IsValid(ent) then
		ent.kh2sora_holdmt = nil
		if why ~= "grabbed" and why ~= "attached" and why ~= "killed" then apart(ent) end
		ent:SetMoveType(mt)
		ent:SetNW2Bool("kh2sora_held", false)
	end
	KH2Sora.Log("MAGNET free ent=%s why=%s", tostring(ent), why)
end

local function forget(ent, why)
	local mt = Magnet.forget(book, ent)
	if mt ~= nil then free(ent, mt, why) end
	return mt
end
function KH2Sora.MagnetGrab(ent) return forget(ent, "grabbed") end

-- ---------------------------------------------------------------- props near people (ours: KH2 has no such objects)
-- a prop and all that is welded, roped or parented to it
local function group(ent)
	local all = constraint and constraint.GetAllConstrainedEntities and constraint.GetAllConstrainedEntities(ent) or {}
	all[ent] = ent
	return all
end
local STACK, TOUCH = 4, 3 -- props deep under a player's feet ; u between two that lie on each other (ours)
-- what carries a player: the prop he stands on, his parent, and the props those lie on
local function burden()
	local under = {}
	for _, p in ipairs(player.GetAll()) do
		for _, g in ipairs({ p:GetGroundEntity() or NULL, p:GetParent() or NULL }) do
			local row = IsValid(g) and not under[g] and { g } or {}
			for _ = 0, STACK do
				local nxt = {}
				for _, e in ipairs(row) do
					under[e] = true
					if e:GetMoveType() == MOVETYPE_VPHYSICS then
						local lo, hi = e:WorldSpaceAABB()
						local m = Vector(TOUCH, TOUCH, TOUCH)
						for _, x in ipairs(ents.FindInBox(lo - m, hi)) do
							if not under[x] and x:GetMoveType() == MOVETYPE_VPHYSICS and x:WorldSpaceAABB().z < lo.z then nxt[#nxt + 1] = x end
						end
					end
				end
				row = nxt
			end
		end
	end
	return under
end
local function burdened(all, under)
	for _, e in pairs(all) do
		if IsValid(e) then
			if e:IsVehicle() or under[e] or (e.IsPlayerHolding and e:IsPlayerHolding()) then return true end
			for _, c in ipairs(e:GetChildren()) do
				if c:IsVehicle() or c:IsPlayer() then return true end
			end
		end
	end
	return false
end
-- prop protection (the CPPI interface, PUBLIC): only what the caster could move with his physgun
local function movable(all, ply)
	if not CPPI then return true end
	for _, e in pairs(all) do
		if IsValid(e) and e.CPPICanPhysgun and e:CPPICanPhysgun(ply) == false then return false end
	end
	return true
end
local function nearPlayer(ent)
	local c, far = ent:WorldSpaceCenter(), Params.magnetPropNear.value + ent:BoundingRadius()
	for _, p in ipairs(player.GetAll()) do
		if p:Alive() and (p:WorldSpaceCenter() - c):Length() < far then return true end
	end
	return false
end
local function unmark(ent)
	local t = pulled[ent]
	pulled[ent] = nil
	if t and t.cb and IsValid(ent) then ent:RemoveCallback("PhysicsCollide", t.cb) end
end
-- the pulled group; a loose prop that one of it hits is marked too (that one only: not what it hits in turn)
local function mark(ply, all)
	local till = CurTime() + Params.magnetPropSafe.value
	for _, e in pairs(all) do
		if IsValid(e) then
			local t = pulled[e] or {}
			t.ply, t.till, pulled[e] = ply, till, t
			if not t.cb and e:GetMoveType() == MOVETYPE_VPHYSICS then
				t.cb = e:AddCallback("PhysicsCollide", function(_, data)
					local o, me = data.HitEntity, pulled[e]
					if not me or not IsValid(o) or o:GetMoveType() ~= MOVETYPE_VPHYSICS or (pulled[o] and pulled[o].cb) then return end
					pulled[o] = { ply = me.ply, till = CurTime() + Params.magnetPropSafe.value }
				end)
			end
		end
	end
end

function KH2Sora.MagnetSpares(ent, dmg)
	if next(pulled) == nil or not IsValid(ent) then return false end
	local p = ent
	if ent:IsVehicle() then
		p = ent.GetDriver and ent:GetDriver() or nil
		if not IsValid(p) then return false end
	elseif not ent:IsPlayer() and not ent:IsNPC() then
		return false
	end
	local att = dmg:GetAttacker()
	local t = pulled[dmg:GetInflictor() or NULL] or pulled[att or NULL]
	if not t or CurTime() > t.till then return false end
	if IsValid(att) and att:IsPlayer() and att ~= t.ply then return false end -- (somebody else's blow, shot or barrel)
	if p == t.ply or not IsValid(t.ply) then return true end
	if p:IsPlayer() then return not KH2Sora.CanHitPlayer(t.ply, p) end
	return KH2Sora.IsFriendly(t.ply, p) -- an NPC: as his spells (sv_combat.lua kindOf)
end
hook.Add("EntityTakeDamage", "kh2sora_magnet", function(ent, dmg)
	if KH2Sora.MagnetSpares(ent, dmg) then return true end
end)
-- somebody takes or throws it: his prop from now on
for _, h in ipairs({ "OnPhysgunPickup", "GravGunOnPickedUp", "GravGunPunt", "OnPlayerPhysicsPickup" }) do
	hook.Add(h, "kh2sora_magnet", function(_, ent)
		if next(pulled) == nil or not IsValid(ent) then return end
		for _, e in pairs(group(ent)) do unmark(e) end
	end)
end

function KH2Sora.MagnetHeld(ent) return held[ent] ~= nil end

function KH2Sora.MagnetCatch(ply, o, ent, kind, row)
	if kind == "prop" then
		local all = group(ent)
		if burdened(all, burden()) then return "skip" end
		if not movable(all, ply) then return "still" end
		mark(ply, all)
		o.props = o.props or {}
		o.props[ent] = true
		return "prop"
	end
	if ent.kh2sora_mob then return "own" end -- (KH2's own reaction to it: sv_mobhit.lua MobCatch, after the hit)
	if kind ~= "npc" then return nil end
	if not held[ent] then
		local d = ent:OBBMaxs() - ent:OBBMins()
		local mt = KH2Sora.ReactType(ent) -- (a push, blow or Master's catch holds it now)
		local busy = KH2Sora.ReactAttached(ent) or (ent.IsPlayerHolding and ent:IsPlayerHolding()) or scripted(ent)
			or (mt == nil and ent:GetNW2Bool("kh2sora_held", false))
		if Magnet.pullable({ kind = kind, friendly = false, walks = (mt or ent:GetMoveType()) == MOVETYPE_STEP, held = busy,
			size = math.max(d.x, d.y, d.z) }) ~= "pull" then return nil end
		KH2Sora.ReactStop(ent) -- (its own move type is back: what we keep is never "held")
	end
	local e = held[ent] or { mt = ent:GetMoveType(), pos = ent:GetPos() }
	Magnet.catch(book, ent, o, e.mt)
	e.h, e.at = Magnet.hold_new(o.serial * 4096 + ent:EntIndex(), row.ks1 or 0, row.ks2 or 0), CurTime()
	held[ent] = e
	ent.kh2sora_holdmt = e.mt
	ent:SetNW2Bool("kh2sora_held", true) -- (sh_move.lua pushBody: not an immovable body)
	still(ent)
	KH2Sora.Log("MAGNET hold ent=%s owner=%d serial=%d r=%.0f", tostring(ent), ply:EntIndex(), o.serial, e.h.hold)
	return "pull"
end

function KH2Sora.MagnetDrop(o, ent)
	if not held[ent] then return end
	local mt = Magnet.release(book, ent, o)
	if mt ~= nil then free(ent, mt, KH2Sora.IsDead(ent) and "killed" or "off") end
end

local function pushProps(ply, o, gfr)
	if not o.props then return end
	o.propGfr = (o.propGfr or 0) + gfr
	if o.propGfr < PROP_GFR then return end
	o.propGfr = 0
	local under = burden()
	for ent in pairs(o.props) do
		local phys = IsValid(ent) and ent:GetPhysicsObject()
		if not phys or not IsValid(phys) then
			o.props[ent] = nil
		elseif phys:IsMotionEnabled() and not burdened(group(ent), under) then
			local d = gm(o.pos) - ent:WorldSpaceCenter()
			local cm = Units.u_to_khcm(d:Length())
			d:Normalize()
			local v = Units.khcm_to_u(math.min(cm * Params.catchPull.value, Params.catchMax.value) * GFR_S)
			local part = PROP_PART
			if nearPlayer(ent) then v, part = math.min(v, Params.magnetPropSlow.value), 1 end -- slow at once
			mark(ply, group(ent))
			phys:Wake()
			phys:AddVelocity((d * v - phys:GetVelocity()) * part)
		end
	end
end

function KH2Sora.MagnetPull(ply, o, gfr)
	if gfr <= 0 then return end
	for ent, e in pairs(held) do
		if Magnet.puller(book, ent) == o and IsValid(ent) then
			local up = ent:WorldSpaceCenter() - ent:GetPos()
			for _ = 1, gfr do
				local mid = e.pos + up
				e.pos = KH2Sora.ReactCatchMove(ent, e.pos, gm(Magnet.pos(e.h, kh(mid), o.pos, o.lv)) - mid, ply)
			end
			ent:SetPos(e.pos)
			e.at = CurTime()
		end
	end
	pushProps(ply, o, gfr)
end

function KH2Sora.MagnetEnd(o, why)
	o.props, o.over = nil, true
	if next(book) == nil then return end
	for _, x in ipairs(Magnet.release_owner(book, o)) do free(x.id, x.state, why) end
end

function KH2Sora.MagnetShove(ent, d, by)
	local e = held[ent]
	if not e then return false end
	e.pos = KH2Sora.ReactCatchMove(ent, e.pos, d, by)
	ent:SetPos(e.pos)
	return true
end

hook.Add("Tick", "kh2sora_magnet", function()
	if next(held) == nil and next(pulled) == nil then return end
	local now = CurTime()
	for ent, t in pairs(pulled) do
		if now > t.till or not IsValid(ent) then unmark(ent) end
	end
	for ent, e in pairs(held) do
		if not IsValid(ent) then
			forget(ent, "removed")
		elseif KH2Sora.IsDead(ent) then
			forget(ent, "killed")
		elseif now - e.at > LOST then
			forget(ent, "lost")
		elseif KH2Sora.ReactAttached(ent) then
			forget(ent, "attached")
		elseif scripted(ent) then
			forget(ent, "script")
		else
			still(ent)
		end
	end
end)

local function all(why)
	for ent in pairs(held) do forget(ent, why) end
end
hook.Add("PreCleanupMap", "kh2sora_magnet", function() all("removed") end)
for _, cv in ipairs({ "kh2sora_feature_magic", "kh2sora_feature_magic2" }) do
	cvars.AddChangeCallback(cv, function(_, _, new)
		if tonumber(new) ~= 1 then all("off") end
	end, "kh2sora_magnet")
end
