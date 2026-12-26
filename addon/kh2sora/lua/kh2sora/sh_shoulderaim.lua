-- Aim at the crosshair with the shoulder camera (weapons plan task 9 fix 1 + follow-up "all aims"; project decision:
-- "Aim at the crosshair", "Yes, all of them"). Shared. Pure maths: core/shouldercam.lua.
-- Everything is derived on the server from its own position, eye angles and the SC constants: the client sends no
-- direction hint. All of it runs only for a Sora player with KH2Sora.ShoulderCamOn (sh_weapons.lua: kh2sora_feature_
-- weapons 1, a gun out, ...): feature 0, other players and NPCs are untouched.
--   KH2Sora.ShoulderEye(ply[, ang]) -> eye, wall   the shoulder camera's eye (SC.eye from the feet and the eye angles,
--     pulled in by a hull trace from feet + SC.UP, the field camera's hull and wall margin); cl_camera.lua shows it
--   KH2Sora.ShoulderAim(ply[, src[, ang]]) -> pt, dir, c | nil   the crosshair point (a MASK_SHOT line from that eye
--     along the eye angles, SC.RANGE, Sora and his weapon ignored) and the unit direction from src (default his shoot
--     pos) to it; nil = keep the eye line (SC.aim_dir: the point nearer than the muzzle, behind, or > SC.MAXDEV off;
--     fix round 5: up to MAXDEV the exact line; between MAXDEV and MAXDEV + SC.DEV_BLEND the eye line turned part way
--     toward the point, and pt is then the point at the same distance ON that line, so a lobbed grenade, a bolt and a
--     bullet all take the same line).
--     Cached per player per frame (client) / tick (server).
-- Per weapon (the hook GMod gives for each):
--   bullets (hitscan HL2 guns, SWEPs): EntityFireBullets (shared, so the client's predicted tracers match) sets
--     data.Dir from data.Src. Only for a player or a weapon (ent:IsWeapon()) owned by one.
--     INTEROP: the hook returns true when it changed the bullet; GMod's hook.Call stops at the first hook that returns
--     a value, so another addon's EntityFireBullets hook that runs after ours does not see Sora's steered shots (and
--     one that returns first skips ours). our notes (weapons).
--   projectiles: crossbow_bolt, npc_grenade_frag (weapon_frag), grenade_ar2 (smg1 alt-fire): OnEntityCreated
--     (server), one tick later (owner and launch velocity are set by then): the launch velocity is turned by the
--     rotation that takes the eye line onto the direction from the projectile to the crosshair point (SC.rotate: the
--     speed and the throw arc relative to the aim are kept, so a grenade is thrown as if aimed at the point).
--     Fix round (wish "lob onto the crosshair"): the two grenades (primary throw, frag attack2 lob / roll too) instead
--     keep their speed and get the launch direction whose ballistic arc lands on the point (SC.lob, grenade_ar2: no drag,
--     its own gravity factor x sv_gravity; SC.lob_drag for the VPhysics frag: physenv gravity + the drag measured on
--     g2), the lower arc; out of range the angle that reaches furthest. Not touched: the gravity gun (weapon_physcannon)
--     and every addon SWEP's own projectile entities (only the three HL2 classes above).
--   toolgun (gmod_tool, Lua) and anything else that traces with util.GetPlayerTrace / Player:GetEyeTrace without its
--     own direction: util.GetPlayerTrace is wrapped (shared) to use ShoulderAim's dir for a Sora player (the original is
--     called otherwise, with the same arguments). Fix round: on the server with the physgun / rpg out the eye angles
--     are already steered (below), so the wrap calls the original unchanged (Q-menu spawns land at the point; no
--     double steer), and the crosshair is computed from the command's original angles (SC.cam_angles). The prop the
--     physgun holds is left out of the crosshair trace. The Use prompt (cl_reaction.lua) traces KH2Sora.UseDir: the
--     line the engine's +use takes (the eye line; the steered line with the physgun / rpg out).
--   physgun and rpg (weapon_physgun, weapon_rpg: C++, they read only the player's eye angles; the rpg's laser dot,
--     which guides its missile, is moved by the weapon along the eye line every command, after our Lua hook ran:
--     measured on g2, a dot moved in PlayerPostThink was overwritten and the missile flew the eye line; last resort,
--     these two classes only, KH2Sora.ShoulderViewSteered(class)): StartCommand
--     (server only) computes the point from the command's own view angles and turns the command's view angles onto it
--     (the client's own view is not touched); SetupMove puts the move angles back to the command's original ones, so
--     the movement (and the client's prediction of it) is unchanged. This trusts nothing new: the view angles are the
--     client's in GMod anyway. Other clients draw that player's pose from those eye angles directly (cl_gunpose.lua).
-- Logs (server, kh2sora_debug_weapons 1): "kh2sora: WPN aim pt=x,y,z ent=<crosshair entity> dev=<deg off the eye
--   line> src=bullets|<projectile class>|weapon_physgun|weapon_rpg ply=N"; per bullet "WPN aim hit ent=.. pos=.. miss=<u from the
--   point>"; projectiles "WPN aim proj hit class=.. ent=.." (first touch / physics hit) and "WPN aim proj end class=..
--   pos=.. miss=.."; "WPN aim physgun pickup ent=..";
--   "WPN aim tool ent=.. hit=x,y,z" (CanTool); "WPN aim lob class=.. speed=.. g=.. angle=.. in_range=0|1" and "WPN aim
--   track ..." (the first second of a grenade's flight); "WPN aim spawned ent=.. pos=.. eyetrace=.. pt=.. miss=..".
--   Pre-flip (I2): "WPN aim lagcomp ent=player#N back=<u> now=x,y,z at=x,y,z" after an "aim pt" on a player (how far
--   lag compensation had moved him back for that trace).
-- Task 10 (lock-on with any weapon, aim steering): one aim point for all of the above, KH2Sora.AimPoint(ply[, src[, ang]])
--   -> pt, dir, how, info | nil, by priority: 1. the lock target (kh2sora_feature_lockon 1, LockTarget valid and alive:
--   KH2Sora.AimLock) -> its WorldSpaceCenter, dir = WK.steer_dir(src, centre, eye line), how "lock", info = the target;
--   2. the shoulder camera's crosshair point (ShoulderAim: dir = SC.aim_dir(src, pt, eye line), = WK.parallax_dir(src, pt)
--   away from its limits),
--   how "xhair", info = the crosshair cache; 3. nil = the engine's eye line. Under a lock (the lock camera runs, the
--   shoulder camera is off: SC.wanted refuses with a lock):
--   bullets of a WK.steered "bullet" weapon and the crossbow bolt ("bolt") go to the target; the frag / SMG grenade
--   are lobbed onto it (the same lob solver; the arc lands at the target's feet, its GetPos: measured, a frag aimed at
--   the centre hit his body flat and bounced back to Sora); the physgun and toolgun keep the lock camera's eye line (no steer:
--   ShoulderAim is nil under a lock, so StartCommand / the GetPlayerTrace wrap leave them alone).
--   RPG (project decision, task 10): under a lock the rocket launches toward the target and flies straight (no homing
--   after the launch): StartCommand turns the command's view angles onto AimPoint (= the target's centre) as it does
--   for the crosshair, restored in SetupMove; one tick after the launch the RPG's laser dot(s) owned by Sora
--   (env_laserdot) are given no owner while that rocket flies, so the missile's dot search (it follows only a dot with
--   its own owner) finds none and it keeps its launch line; the owner is put back when the rocket is gone. Log
--   "WPN steer ent=.. off=.. src=weapon_rpg" (the press) and "WPN aim rpg straight dots=N rockets=N". The dots stay
--   ownerless until the last locked rocket is gone, so an unlocked rocket fired meanwhile does not home either.
--   Fix round 1 (wish "stick where it lands"): a frag thrown at a locked target freezes at its first impact (not on
--   Sora) and goes off there; log "WPN aim frag stick pos=.. miss=..". Unlocked throws keep GMod's physics.
--   Task 11 (decided): that stop is only for a ground first impact (the frag within GROUND_GAP of the ground straight below
--   it); a first impact on a body (player / NPC / NextBot) or a wall drops it straight down (velocity zeroed, debris
--   collision group so it falls through the body) and freezes it on the ground beneath: "WPN aim frag drop why=body|wall
--   from=.. ground=.." then "WPN aim frag stick .. on=ground drop=body|wall fall=<u>". The locked lob (and so the stick)
--   is only for the HL2 weapon that throws that grenade (LOB: npc_grenade_frag <- weapon_frag, grenade_ar2 <-
--   weapon_smg1); an addon weapon that spawns those classes is not steered under a lock.
--   Logs (server, kh2sora_debug_weapons 1): "WPN steer ent=<target> off=<deg between the eye line and the steered
--   line> src=bullets|crossbow_bolt|<grenade class>" per locked shot / projectile, "WPN parallax off=<deg>" per
--   crosshair-steered bullet call; "WPN dmg ..." is sh_weapons.lua's EntityTakeDamage line.
-- Task 10 carried minor: NW2 kh2sora_physheld is set only with kh2sora_feature_weapons 1 and cleared when the physgun
--   stops being the active weapon (switch, strip: checked every command), on death and on the drop.
KH2Sora = KH2Sora or {}

local SC = include("kh2sora/core/shouldercam.lua")
local WK = include("kh2sora/core/weaponkind.lua")
assert(WK, "kh2sora: weaponkind did not load")
local cvLockon = GetConVar("kh2sora_feature_lockon")
local Units = include("kh2sora/core/units.lua")
local Actor = include("kh2sora/core/actor.lua")
SC.LOB_DT = engine.TickInterval() -- final review m5: this server's own tick (core's 1/66 is the default)
local Params = include("kh2sora/core/params.lua")
local FieldCam = include("kh2sora/core/fieldcam.lua")
assert(SC and Units and Params and FieldCam, "kh2sora: shouldercam / units / params / fieldcam did not load")

local HULL = Units.khcm_to_u(Params.camHull.value) -- cl_camera.lua's field camera hull (GUESS)
local HULL_MINS, HULL_MAXS = Vector(-HULL, -HULL, -HULL), Vector(HULL, HULL, HULL)
local MARGIN = Units.khcm_to_u(FieldCam.preset(0).wallMargin)
local function camFilter(ent) -- the camera ignores characters (as cl_camera.lua's traceFilter)
	return not Actor.is(ent)
end

local function dbg() return SERVER and KH2Sora.WeaponDebug and KH2Sora.WeaponDebug() end
local function entName(e)
	return IsValid(e) and (e:GetClass() .. "#" .. e:EntIndex()) or "none"
end
local function trName(tr)
	if not tr.Hit then return "none" end
	if tr.HitWorld then return "world" end
	return IsValid(tr.Entity) and entName(tr.Entity) or "?"
end
local function v3(v) return { v.x, v.y, v.z } end

function KH2Sora.ShoulderEye(ply, ang)
	local a, p = ang or ply:EyeAngles(), ply:GetPos()
	local e = SC.eye({ p.x, p.y, p.z }, a.y, a.p)
	local head, eye = p + Vector(0, 0, SC.UP), Vector(e[1], e[2], e[3])
	local filter = KH2Sora.NotTown(ply, camFilter)
	local tr = util.TraceHull({ start = head, endpos = eye, mins = HULL_MINS, maxs = HULL_MAXS, mask = MASK_SOLID,
		filter = filter })
	if tr.StartSolid then
		tr = util.TraceLine({ start = head, endpos = eye, mask = MASK_SOLID, filter = filter })
		if tr.StartSolid then return head, true end
	end
	if tr.Hit then return tr.HitPos + tr.HitNormal * MARGIN, true end
	return eye, false
end

local function stamp()
	return CLIENT and FrameNumber() or engine.TickCount()
end

-- the crosshair point (cached): { pt, tr, fwd, eye }
local function crosshair(ply, ang)
	-- fix round: with the physgun / rpg out the server's eye angles are already turned onto the point; the camera's are
	-- the command's original ones (StartCommand below), else the point would be aimed at twice
	ang = ang or SC.cam_angles(ply:EyeAngles(), SERVER and ply.kh2sora_moveang or nil)
	local c = ply.kh2sora_xhair
	local now, pos = stamp(), ply:GetPos()
	if c and c.t == now and c.pos == pos and c.ang == ang then return c end
	local eye = KH2Sora.ShoulderEye(ply, ang)
	local fwd = ang:Forward()
	-- the prop the physgun holds is not a target (fix round: the held prop under the crosshair pulled the aim onto itself)
	local tr = util.TraceLine({ start = eye, endpos = eye + fwd * SC.RANGE, mask = MASK_SHOT,
		filter = KH2Sora.NotTown(ply, { ply, ply:GetActiveWeapon(), ply:GetNW2Entity("kh2sora_physheld") }) })
	c = { t = now, pos = pos, ang = Angle(ang.p, ang.y, ang.r), pt = tr.HitPos, tr = tr, fwd = fwd, eye = eye }
	ply.kh2sora_xhair = c
	return c
end

function KH2Sora.ShoulderAim(ply, src, ang)
	if not (KH2Sora.ShoulderCamOn and KH2Sora.ShoulderCamOn(ply)) then return nil end
	local c = crosshair(ply, ang)
	src = src or ply:GetShootPos()
	-- nearer than the muzzle / behind / more than MAXDEV + DEV_BLEND off: nil; up to MAXDEV the exact line to the point;
	-- between MAXDEV and MAXDEV + DEV_BLEND the eye line turned part way toward it (fix round 5, SC.aim_dir)
	local d, w = SC.aim_dir(v3(src), v3(c.pt), v3(c.fwd))
	if not d then return nil end
	local dir = Vector(d[1], d[2], d[3])
	if w < 1 then -- fix round 5 (re-review 4 m-e): the point the projectiles aim at lies on the bullets' line
		return src + dir * src:Distance(c.pt), dir, c
	end
	return c.pt, dir, c
end

-- the lock target the weapons aim at: kh2sora_feature_lockon 1, valid and alive (a killed NPC is not steered at)
function KH2Sora.AimLock(ply)
	if not (cvLockon and cvLockon:GetBool() and ply.GetLockTarget) then return nil end
	local t = ply:GetLockTarget()
	if not IsValid(t) then return nil end
	if t:IsPlayer() then
		if not t:Alive() then return nil end
	elseif KH2Sora.IsDead and KH2Sora.IsDead(t) then -- sh_target.lua's rule (NPCs / NextBots: 0 health with a max)
		return nil
	end
	return t
end

-- the one aim point (header "Task 10"): lock > crosshair > nil (the engine's eye line)
function KH2Sora.AimPoint(ply, src, ang)
	src = src or ply:GetShootPos()
	local t = KH2Sora.AimLock(ply)
	if t then
		local pt = Actor.point_drawn(t)
		local d = WK.steer_dir(v3(src), v3(pt), v3(ply:GetAimVector()))
		return pt, Vector(d[1], d[2], d[3]), "lock", t
	end
	local pt, dir, c = KH2Sora.ShoulderAim(ply, src, ang)
	if pt then return pt, dir, "xhair", c end
	return nil
end

local function offDeg(a, b)
	return math.deg(math.acos(math.Clamp(a:GetNormalized():Dot(b:GetNormalized()), -1, 1)))
end

-- pre-flip (I2, test only, kh2sora_debug_weapons 1): every player's position at the end of the last server tick,
-- outside any lag compensation; a crosshair trace that hits a player logs how far the engine had moved him back
-- ("WPN aim lagcomp ent=player#N back=<u> now=.. at=..": back ~ his speed x the shooter's interp + latency when the
-- trace is lag compensated, ~0 when not)
local tickPos = {}
if SERVER then
	hook.Add("Tick", "kh2sora_aim_lagcomp", function()
		if not dbg() then
			if next(tickPos) then tickPos = {} end
			return
		end
		for _, p in ipairs(player.GetAll()) do tickPos[p] = p:GetPos() end
	end)
end

local function aimLog(ply, pt, dir, c, what)
	if not dbg() then return end
	local dev = math.deg(math.acos(math.Clamp(dir:Dot(c.fwd), -1, 1)))
	KH2Sora.Log("WPN aim pt=%.1f,%.1f,%.1f ent=%s dev=%.1f src=%s ply=%d", pt.x, pt.y, pt.z, trName(c.tr), dev, what,
		ply:EntIndex())
	local e = c.tr and c.tr.Entity
	if SERVER and IsValid(e) and e:IsPlayer() and tickPos[e] then
		local now, at = tickPos[e], e:GetPos()
		KH2Sora.Log("WPN aim lagcomp ent=%s back=%.1f now=%.1f,%.1f,%.1f at=%.1f,%.1f,%.1f", entName(e), now:Distance(at),
			now.x, now.y, now.z, at.x, at.y, at.z)
	end
end

local function soraOwner(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return KH2Sora.IsSora(ent) and ent or nil end
	local o = ent:GetOwner()
	if not (IsValid(o) and o:IsPlayer()) and ent.GetInternalVariable then
		o = ent:GetInternalVariable("m_hThrower") -- grenades keep their thrower here
	end
	if IsValid(o) and o:IsPlayer() and KH2Sora.IsSora(o) then return o end
	return nil
end

-- ---- bullets
hook.Add("EntityFireBullets", "kh2sora_shoulder_aim", function(ent, data)
	if not KH2Sora.WeaponsOn() or not IsValid(ent) then return end
	if not ent:IsPlayer() and not ent:IsWeapon() then return end -- re-review minor: players and their weapons only
	local ply = soraOwner(ent)
	if not ply then return end
	local pt, dir, how, c = KH2Sora.AimPoint(ply, data.Src)
	if not pt then return end
	if how == "lock" then
		-- task 10: only a bullet weapon's shots go to the lock target (W3: never the toolgun)
		local w = ply:GetActiveWeapon()
		if not (IsValid(w) and WK.steered(w:GetHoldType(), w:GetClass()) == "bullet") then return end
		if dbg() then KH2Sora.Log("WPN steer ent=%s off=%.1f src=bullets", tostring(c), offDeg(data.Dir, dir)) end
	else
		if dbg() then KH2Sora.Log("WPN parallax off=%.1f", offDeg(data.Dir, dir)) end
		aimLog(ply, pt, dir, c, "bullets")
	end
	data.Dir = dir
	if dbg() then -- where the bullet really went (live check)
		local cb = data.Callback
		data.Callback = function(att, tr, dmg)
			KH2Sora.Log("WPN aim hit ent=%s pos=%.1f,%.1f,%.1f miss=%.1f", trName(tr), tr.HitPos.x, tr.HitPos.y,
				tr.HitPos.z, tr.HitPos:Distance(pt))
			if cb then return cb(att, tr, dmg) end
		end
	end
	return true -- see INTEROP in the header
end)

-- ---- toolgun and other eye traces (shared)
util.kh2sora_GetPlayerTrace = util.kh2sora_GetPlayerTrace or util.GetPlayerTrace
local origTrace = util.kh2sora_GetPlayerTrace
function util.GetPlayerTrace(ply, dir, ...)
	-- fix round: on the server with the physgun / rpg out the eye angles already point at the crosshair (StartCommand):
	-- the original trace, unchanged (no second steer)
	if dir == nil and KH2Sora.WeaponsOn() and IsValid(ply) and ply:IsPlayer() and KH2Sora.IsSora(ply)
		and not (SERVER and ply.kh2sora_moveang) then
		local _, d = KH2Sora.ShoulderAim(ply)
		if d then dir = d end
	end
	return origTrace(ply, dir, ...)
end

hook.Add("CanTool", "kh2sora_shoulder_aim", function(ply, tr, mode)
	if dbg() and KH2Sora.IsSora(ply) then
		KH2Sora.Log("WPN aim tool mode=%s ent=%s hit=%.1f,%.1f,%.1f", tostring(mode), trName(tr), tr.HitPos.x,
			tr.HitPos.y, tr.HitPos.z)
	end
end)

-- weapons whose aim the server turns through the command's view angles (C++ weapons that read only the eye angles)
local VIEW_STEERED = { weapon_physgun = true, weapon_rpg = true }
function KH2Sora.ShoulderViewSteered(class)
	return VIEW_STEERED[class] == true
end

-- fix round: the line the engine's +use takes (FindUseEntity reads the eye angles): the eye line, except with the
-- physgun / rpg out under the shoulder camera, where the server has turned the eye angles onto the crosshair point.
-- cl_reaction.lua's Use prompt traces along this, so the prompt and the real +use agree.
function KH2Sora.UseDir(ply)
	local w = ply:GetActiveWeapon()
	if CLIENT and IsValid(w) and KH2Sora.ShoulderViewSteered(w:GetClass()) then
		local d
		if w:GetClass() == "weapon_rpg" then -- task 10: the rpg's view is turned onto the lock target too
			d = select(2, KH2Sora.AimPoint(ply))
		else
			d = select(2, KH2Sora.ShoulderAim(ply))
		end
		if d then return d end
	end
	return ply:GetAimVector()
end

if CLIENT then return end

-- ---- projectiles (server)
local PROJ = { crossbow_bolt = true, npc_grenade_frag = true, grenade_ar2 = true }
-- wish "lob onto the crosshair": these follow a ballistic arc solved onto the point (SC.lob, lower arc; out of range the
-- max-range angle) at their own launch speed and the gravity the engine gives them; the bolt is turned (SC.rotate)
-- (task 11: the value is the HL2 weapon that throws it; under a lock only that weapon's grenades are lobbed)
local LOB = { npc_grenade_frag = "weapon_frag", grenade_ar2 = "weapon_smg1" }
local cvGravity = GetConVar("sv_gravity")
-- gravity on ent (u/s^2): VPhysics = the physics environment's; else sv_gravity x the entity's own gravity factor
local function gravityOf(ent, ph)
	if IsValid(ph) then
		if not ph:IsGravityEnabled() then return 0 end
		return -physenv.GetGravity().z
	end
	local f = ent:GetGravity()
	if f == 0 then f = 1 end
	return (cvGravity and cvGravity:GetFloat() or 600) * f
end

-- debug: the first second of the flight (measures gravity and drag)
local function track(ent, g)
	if not dbg() then return end
	local t0, n = CurTime(), 0
	local name = "kh2sora_track_" .. ent:EntIndex()
	timer.Create(name, 0.1, 10, function()
		if not IsValid(ent) then return timer.Remove(name) end
		n = n + 1
		local ph = ent:GetMoveType() == MOVETYPE_VPHYSICS and ent:GetPhysicsObject() or nil
		local p, v = ent:GetPos(), IsValid(ph) and ph:GetVelocity() or ent:GetVelocity()
		KH2Sora.Log("WPN aim track class=%s t=%.2f pos=%.1f,%.1f,%.1f vel=%.1f,%.1f,%.1f vh=%.1f g=%.0f", ent:GetClass(),
			CurTime() - t0, p.x, p.y, p.z, v.x, v.y, v.z, v:Length2D(), g)
	end)
end
-- rpg_missile: weapon_rpg is view-steered (below), the missile already leaves along the aim and its dot is on the point

local function projLog(ent, what)
	if not (dbg() and ent.kh2sora_aimpt) then return end
	local p = ent:GetPos()
	KH2Sora.Log("WPN aim proj %s class=%s pos=%.1f,%.1f,%.1f miss=%.1f", what, ent:GetClass(), p.x, p.y, p.z,
		p:Distance(ent.kh2sora_aimpt))
end

-- ---- locked frag landing (task 11, user): a body or wall first impact drops the frag straight down onto the ground
local GROUND_GAP = 4 -- u between the frag's bottom and the ground that still counts as "on the ground" (GUESS)
local DROP_MAX = 3 -- s: the drop is frozen where it is after this long at the latest (GUESS)
local function isChar(ent)
	return IsValid(ent) and Actor.is(ent)
end
-- the ground straight below e (world or a prop, characters ignored) -> z, name | nil
local function groundBelow(e)
	local p = e:GetPos()
	local tr = util.TraceLine({ start = p, endpos = p - Vector(0, 0, 4096), mask = MASK_SOLID,
		filter = function(x) return x ~= e and not isChar(x) end })
	if not tr.Hit then return nil, "none" end
	return tr.HitPos.z, trName(tr)
end
local function fragDrop(e, eph, gz, h, pt, why, gname)
	-- it falls through the body it hit (debris: world and static only); the trace above already found the ground,
	-- a prop under it is caught by the height check below
	e:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	eph:Wake()
	local from = e:GetPos()
	if dbg() then
		KH2Sora.Log("WPN aim frag drop why=%s from=%.1f,%.1f,%.1f ground=%s on=%s", why, from.x, from.y, from.z,
			gz and string.format("%.1f", gz) or "none", gname)
	end
	local t0, name = CurTime(), "kh2sora_fragdrop_" .. e:EntIndex()
	timer.Create(name, 0.03, math.ceil(DROP_MAX / 0.03) + 1, function()
		if not IsValid(e) or not IsValid(eph) then return timer.Remove(name) end
		local q, t = e:GetPos(), CurTime() - t0
		local landed = gz and q.z <= gz + h + GROUND_GAP
		local rest = t > 0.2 and eph:GetVelocity():Length() < 5
		if not (landed or rest or t >= DROP_MAX) then return end
		timer.Remove(name)
		if gz and q.z < gz + h then
			q = Vector(q.x, q.y, gz + h)
			e:SetPos(q)
		end
		eph:SetVelocity(Vector(0, 0, 0))
		eph:EnableMotion(false)
		if dbg() then
			KH2Sora.Log("WPN aim frag stick pos=%.1f,%.1f,%.1f miss=%.1f on=ground drop=%s fall=%.1f t=%.2f", q.x, q.y,
				q.z, q:Distance(pt), why, from.z - q.z, t)
		end
	end)
end

hook.Add("OnEntityCreated", "kh2sora_shoulder_proj", function(ent)
	if not KH2Sora.WeaponsOn() then return end
	if ent:GetClass() == "rpg_missile" then -- the view-steered rocket: where it ends (debug); straight under a lock
		timer.Simple(0, function()
			local ply = IsValid(ent) and soraOwner(ent)
			if not ply then return end
			if dbg() and ply.kh2sora_steerpt then ent.kh2sora_aimpt = ply.kh2sora_steerpt end
			if not ply.kh2sora_steerlock then return end
			-- task 10 (project decision): no homing after the launch: the missile follows only a laser dot with its own owner.
			-- Fix round 1 (review minor): the dots are kept on the player and stay ownerless until the LAST locked rocket
			-- is gone (a second rocket found them already ownerless and the first one's removal let it home)
			if not ply.kh2sora_rpgdots then
				local dots = {}
				for _, d in ipairs(ents.FindByClass("env_laserdot")) do
					if d:GetOwner() == ply then
						d:SetOwner(NULL)
						dots[#dots + 1] = d
					end
				end
				ply.kh2sora_rpgdots, ply.kh2sora_rpgn = dots, 0
			end
			ply.kh2sora_rpgn = ply.kh2sora_rpgn + 1
			ent.kh2sora_dotowner = ply
			if dbg() then
				KH2Sora.Log("WPN aim rpg straight dots=%d rockets=%d ent=%s", #ply.kh2sora_rpgdots, ply.kh2sora_rpgn,
					tostring(ply.kh2sora_steerlock))
			end
		end)
		return
	end
	if not PROJ[ent:GetClass()] then return end
	timer.Simple(0, function()
		if not IsValid(ent) then return end
		local ply = soraOwner(ent)
		if not ply then return end
		local pt, dir, how, c = KH2Sora.AimPoint(ply, ent:GetPos())
		if not pt then return end
		local class = ent:GetClass()
		if how == "lock" and class == "crossbow_bolt" then -- task 10: the bolt only from a "bolt" weapon (the crossbow)
			local w = ply:GetActiveWeapon()
			if not (IsValid(w) and WK.steered(w:GetHoldType(), w:GetClass()) == "bolt") then return end
		end
		if how == "lock" and LOB[class] then -- task 11: the locked lob only from the HL2 weapon that throws it
			local w = ply:GetActiveWeapon()
			if not (IsValid(w) and w:GetClass() == LOB[class]) then return end
		end
		local fwd = how == "lock" and ply:GetAimVector() or c.fwd -- the line the engine launched it along
		-- task 10 (measured on g2): a frag lobbed onto a locked citizen's centre came in flat (-2.5 deg), hit his body,
		-- bounced back and went off at Sora's feet; under a lock the lob lands at the target's feet (GetPos) instead
		if how == "lock" and LOB[class] then pt = c:GetPos() end
		local ph = ent:GetMoveType() == MOVETYPE_VPHYSICS and ent:GetPhysicsObject() or nil
		local v = IsValid(ph) and ph:GetVelocity() or ent:GetVelocity()
		local nv
		if LOB[ent:GetClass()] then
			local speed, g = v:Length(), gravityOf(ent, ph)
			local d, deg, inr = SC.lob_drag(v3(ent:GetPos()), v3(pt), speed, g, IsValid(ph) and SC.FRAG_DRAG or 0) -- VPhysics air drag (measured)
			if not d then return end
			nv = Vector(d[1], d[2], d[3]) * speed
			if dbg() then
				KH2Sora.Log("WPN aim lob class=%s speed=%.0f g=%.0f angle=%.2f in_range=%d", ent:GetClass(), speed, g, deg,
					inr and 1 or 0)
			end
			track(ent, g)
		else
			local r = SC.rotate(v3(v), v3(fwd), v3(dir))
			nv = Vector(r[1], r[2], r[3])
		end
		if IsValid(ph) then
			ph:SetVelocity(nv)
		else
			ent:SetLocalVelocity(nv)
			ent:SetAngles(nv:Angle())
		end
		ent.kh2sora_aimpt = pt
		if how == "lock" then
			if dbg() then KH2Sora.Log("WPN steer ent=%s off=%.1f src=%s", tostring(c), offDeg(v, nv), class) end
		else
			aimLog(ply, pt, dir, c, class)
		end
		-- fix round 1 (wish "stick where it lands"): a frag thrown at a LOCKED target stops at its first impact (frozen
		-- next tick: physics may not be changed inside the collision callback) and goes off there on its own timer;
		-- unlocked throws keep GMod's physics
		local stick = how == "lock" and class == "npc_grenade_frag" and IsValid(ph)
		if IsValid(ph) and (dbg() or stick) then
			local function firstHit(e, hitEnt, hitPos, via, normal)
				if e.kh2sora_hitlogged then return end
				if hitEnt == ply then return end -- its thrower does not count as the landing
				e.kh2sora_hitlogged = true
				e.kh2sora_fraghit = nil
				if dbg() then
					KH2Sora.Log("WPN aim proj hit class=%s ent=%s pos=%.1f,%.1f,%.1f miss=%.1f via=%s", e:GetClass(),
						hitEnt and hitEnt:IsWorld() and "world" or entName(hitEnt), hitPos.x, hitPos.y, hitPos.z,
						hitPos:Distance(pt), via)
				end
				if not stick then return end
				local hitChar = isChar(hitEnt)
				local nz = normal and normal.z or nil
				-- pre-flip review I1: where the frag WAS at the contact; the stop below runs a tick later, when the frag
				-- has flown on (or bounced back) one tick's travel (~35 u at tick 33, ~17 u at 66), so it is put back here
				-- (measured on srcds at tick 33: the ENTITY position here still lags a tick, 20-30 u before a wall or a body;
				-- the physics contact point and the physics object are current): the physics path = the contact point
				-- moved back by the frag's half size along the normal, the damage path = the physics object's position
				local hitAt
				local hph = e:GetPhysicsObject()
				if via == "physics" and hitPos and normal then
					hitAt = hitPos - normal * (-e:OBBMins().z)
				elseif IsValid(hph) then
					hitAt = hph:GetPos()
				else
					hitAt = e:GetPos()
				end
				timer.Simple(0, function()
					if not IsValid(e) then return end
					local eph = e:GetPhysicsObject()
					if not IsValid(eph) then return end
					eph:SetVelocity(Vector(0, 0, 0))
					eph:AddAngleVelocity(-eph:GetAngleVelocity())
					eph:SetPos(hitAt)
					e:SetPos(hitAt)
					-- task 11 (decided): only a ground first impact stops where it is; a body or a wall drops it straight down
					-- onto the ground beneath and stops it there (never hangs mid-air). Fix round 1 (review M2 / M3):
					-- "ground" = the contact normal on the physics path (a prop top counts); no ground below = plain
					-- physics, not frozen
					local gz, gname = groundBelow(e)
					local h, q = -e:OBBMins().z, e:GetPos()
					local what = SC.frag_landing(hitChar, nz, gz, q.z, h, GROUND_GAP)
					if what == "fall" then
						if dbg() then
							KH2Sora.Log("WPN aim frag drop why=%s from=%.1f,%.1f,%.1f ground=none on=physics",
								hitChar and "body" or "wall", q.x, q.y, q.z)
						end
						return
					end
					if what == "stop" then
						eph:EnableMotion(false)
						if dbg() then
							KH2Sora.Log("WPN aim frag stick pos=%.1f,%.1f,%.1f miss=%.1f on=ground", q.x, q.y, q.z,
								q:Distance(pt))
						end
						return
					end
					fragDrop(e, eph, gz, h, pt, hitChar and "body" or "wall", gname)
				end)
			end
			ent:AddCallback("PhysicsCollide", function(e, data)
				firstHit(e, data.HitEntity, data.HitPos, "physics", data.HitNormal)
			end)
			-- task 11 (measured on g2): a frag that hits an NPC's body gives no PhysicsCollide (the citizen took the
			-- frag's 0.1 impact damage, the first callback was the floor behind him): the impact damage counts as the hit
			if stick then ent.kh2sora_fraghit = firstHit end
		end
	end)
end)

-- fix round 1 (review M4): sv_hurt.lua returns true for a rolling Sora (i-frames) before this hook can run, so a locked
-- frag that hits a rolling Sora's body is only seen at its next physics contact
hook.Add("EntityTakeDamage", "kh2sora_shoulder_fraghit", function(target, dmg)
	if not KH2Sora.WeaponsOn() then return end -- fix round 1 (review M1)
	local inf = dmg:GetInflictor()
	if not (IsValid(inf) and inf.kh2sora_fraghit and isChar(target)) then return end
	if dmg:IsExplosionDamage() then return end
	local iph = inf:GetPhysicsObject() -- pre-flip review I1: the physics position is current, the entity's lags a tick
	inf.kh2sora_fraghit(inf, target, IsValid(iph) and iph:GetPos() or inf:GetPos(), "damage")
end)

hook.Add("EntityRemoved", "kh2sora_shoulder_proj", function(ent)
	if ent.kh2sora_aimpt then projLog(ent, "end") end
	local o = ent.kh2sora_dotowner
	if o then -- task 10: the RPG's dot gets its owner back once the last straight (locked) rocket is gone
		if not (IsValid(o) and o.kh2sora_rpgdots) then return end
		o.kh2sora_rpgn = (o.kh2sora_rpgn or 1) - 1
		if o.kh2sora_rpgn > 0 then return end
		for _, d in ipairs(o.kh2sora_rpgdots) do
			if IsValid(d) then d:SetOwner(o) end
		end
		o.kh2sora_rpgdots, o.kh2sora_rpgn = nil, nil
	end
end)

-- ---- physgun / rpg (server, last resort): the command's view angles onto the crosshair point, the move angles kept
local function physgunOn(ply)
	if not (KH2Sora.WeaponsOn() and KH2Sora.IsSora(ply)) then return false end
	local w = ply:GetActiveWeapon()
	return IsValid(w) and KH2Sora.ShoulderViewSteered(w:GetClass())
end

local function clearHeld(ply)
	if IsValid(ply:GetNW2Entity("kh2sora_physheld")) then ply:SetNW2Entity("kh2sora_physheld", NULL) end
end

hook.Add("StartCommand", "kh2sora_shoulder_physgun", function(ply, cmd)
	ply.kh2sora_moveang = nil
	if ply.kh2sora_physheld_on then -- task 10 minor: cleared once the physgun is not the active weapon (switch, strip)
		local w = ply:GetActiveWeapon()
		if not (KH2Sora.WeaponsOn() and IsValid(w) and w:GetClass() == "weapon_physgun") then
			clearHeld(ply)
			ply.kh2sora_physheld_on = nil
		end
	end
	ply.kh2sora_steerlock = nil
	if not physgunOn(ply) then return end
	local C = cmd:GetViewAngles()
	local class = ply:GetActiveWeapon():GetClass()
	local pt, dir, how, c
	if class == "weapon_rpg" then
		pt, dir, how, c = KH2Sora.AimPoint(ply, nil, C) -- task 10: the lock target first (project decision)
	else
		pt, dir, c = KH2Sora.ShoulderAim(ply, nil, C) -- the physgun: the crosshair only (a lock keeps the eye line)
		how = "xhair"
	end
	if not pt then return end
	local A = dir:Angle()
	A.p = math.NormalizeAngle(A.p)
	cmd:SetViewAngles(A)
	ply.kh2sora_moveang = C
	ply.kh2sora_steerpt = pt
	if how == "lock" then ply.kh2sora_steerlock = c end
	if cmd:KeyDown(IN_ATTACK) and not ply.kh2sora_physlog then
		if how == "lock" then
			if dbg() then
				KH2Sora.Log("WPN steer ent=%s off=%.1f src=%s", tostring(c), offDeg(C:Forward(), dir), class)
			end
		else
			aimLog(ply, pt, dir, c, class)
		end
	end
	ply.kh2sora_physlog = cmd:KeyDown(IN_ATTACK) or nil
end)

hook.Add("SetupMove", "kh2sora_shoulder_physgun", function(ply, mv)
	local C = ply.kh2sora_moveang
	if C then mv:SetMoveAngles(C) end
end)

hook.Add("OnPhysgunPickup", "kh2sora_shoulder_aim", function(ply, ent)
	if not (KH2Sora.WeaponsOn() and KH2Sora.IsSora(ply)) then return end
	ply:SetNW2Entity("kh2sora_physheld", ent) -- not a crosshair target while held (crosshair above)
	ply.kh2sora_physheld_on = true
	if dbg() then KH2Sora.Log("WPN aim physgun pickup ent=%s", entName(ent)) end
end)

hook.Add("PhysgunDrop", "kh2sora_shoulder_aim", function(ply, ent)
	clearHeld(ply)
	ply.kh2sora_physheld_on = nil
end)

hook.Add("PlayerDeath", "kh2sora_shoulder_aim", function(ply)
	if not ply.kh2sora_physheld_on then return end -- review minor: nothing to do (feature 0: never set)
	clearHeld(ply)
	ply.kh2sora_physheld_on = nil
end)
hook.Add("PlayerSilentDeath", "kh2sora_shoulder_aim", function(ply)
	if not ply.kh2sora_physheld_on then return end
	clearHeld(ply)
	ply.kh2sora_physheld_on = nil
end)

-- debug (live check of the double steer): every prop a Sora spawns (Q menu: gm_spawn) and where it landed
hook.Add("PlayerSpawnedProp", "kh2sora_shoulder_aim", function(ply, model, ent)
	if not (dbg() and KH2Sora.IsSora(ply)) then return end
	local p = ent:GetPos()
	local et = ply:GetEyeTrace()
	local pt = KH2Sora.ShoulderAim(ply) or et.HitPos
	KH2Sora.Log("WPN aim spawned ent=%s pos=%.1f,%.1f,%.1f eyetrace=%.1f,%.1f,%.1f pt=%.1f,%.1f,%.1f miss=%.1f eyemiss=%.1f",
		entName(ent), p.x, p.y, p.z, et.HitPos.x, et.HitPos.y, et.HitPos.z, pt.x, pt.y, pt.z,
		Vector(p.x, p.y, 0):Distance(Vector(pt.x, pt.y, 0)), et.HitPos:Distance(pt))
end)
