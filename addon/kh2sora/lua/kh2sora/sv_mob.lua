-- Heartless and Nobodies on the server: they are put, run, hit, hurt and taken away here (our notes, "The interfaces").
-- Each is its own run of KH2's script (core/mobrun.lua) on the bosses' ground; what a boss sends and shows goes out through sv_boss.lua's own functions
-- (KH2Sora.BossShare). Loaded after sv_boss.lua. kh2sora_feature_enemies 0: nothing runs, nothing is loaded.
--   KH2Sora.MobSpawn(name, pos, yaw, by, opt) -> ent | nil, why     pos = its feet, yaw deg; by = the player who called it | nil; opt = { level, group, delay, story } |
--       nil: level instead of kh2sora_enemy_level, group = a word of the caller's (comes back in MobGone), delay = s until it is there.
--       why = "off" | "nobuild" (this server's build has it not) | "full" (core/mobcap.lua) | "ring" (a boss fight is on there) | "place"
--       (something solid is there)
--   KH2Sora.MobRemove(ent, how)         how = "leave" (KH2's own act: it fades) | "now"
--   KH2Sora.MobOf(ent) -> mob | nil     core/mobrun.lua's     KH2Sora.Mobs() -> { [ent] = mob }; Mobs(true): with those that are only there for a hold (haunts)
--   KH2Sora.MobFight(ent) -> f | nil    its record, in the shape of a boss's fight for the functions of KH2Sora.BossShare: { ent, run, mob, name, ring, ply = { [id] = player },
--       clock, send, hist, balls, body, stamp, room, since, at, hold, killer = the player who beat it | nil, .. }
--   KH2Sora.MobMay(ply) -> bool         may he call one (kh2sora_enemy_admins; Global2 "kh2sora_enemy_who" tells the menus "admins" | "all")
--   KH2Sora.MobRegister(name, def, row) a kind made by hand (core/bosstest.lua)
--   KH2Sora.MobHolding(p) -> f | nil    the record of the enemy that holds him (f.hold)
--   KH2Sora.MobPress(p, cmd, slot)      a reaction command he pressed (plan T8 makes it; nil until then)
--   KH2Sora.MobModules(m, need)         sv_boss.lua's load calls it: our cores beside its own, each file once
-- Hooks: "KH2Sora.MobGone" (ent, name, by = the player who beat it | nil, group), once for each, however it went;
--   "KH2Sora.MobEvent" (ent, mob, event, t): { "prize", row } and { "shout", act, spread }, t = its KH2 frame's server time
-- Global2 "kh2sora_enemy_list" = "shadow=Shadow;..": the kinds this server can call (the menus)
--   KH2Sora.MobSees(f, ply) -> bool     may this enemy aim at him: asked for each enemy and each player it could be, every tick, and once
--       at its spawn: f.mob and f.run are still nil then. Within 40 m (core/mobview.lua), or he hit it from farther a moment ago; never in another area of the town
--   KH2Sora.MobHears(ent) -> { ply, .. }     who is sent its effects and sounds: whoever has been within HEAR of it once. One list, used again: not to be kept
-- Many at once (core/mobview.lua): f.send.step goes by its nearest player. Nobody within 44 m, and it stands idle on the ground: f.rest, its script stands still and nothing
--   is sent. A player who comes, a hit, a shout wakes it in the same tick
--   KH2Sora.MobOff = { think, send, fx }     true = that part does not run (measuring: plan T11): its script; its places on the wire; its effects and sounds
--   KH2Sora.MobShare                    for sv_mobhit.lua
-- Asked for if they are there (sv_mobrc.lua, plan T8): KH2Sora.MobHoldFrame(f, evs, ft) after each KH2 frame of its script, KH2Sora.MobHoldTick(f) once a tick,
--   KH2Sora.MobLetGo(f) when it goes, however: nobody stays held
-- An enemy that is gone while a player still flies in the hold it began (Rising Sun): haunts, below. MobGone is told at once, KH2Sora.Mobs() and the limit know it no more
-- Whom they may aim at (MobSees comes after that): every living player who is not hidden from NPCs (notarget, ai_ignoreplayers), watching, in a vehicle, beaten, or in a boss's fight.
-- Log: "MOB ..": spawn, gone, off, ERROR (one line; only the one with the error goes); kh2sora_debug_boss 1: each hit
if not SERVER then return end
KH2Sora = KH2Sora or {}

local MobGen, MobCap = include("kh2sora/core/mobgen.lua"), include("kh2sora/core/mobcap.lua")
local Actor, MobView = include("kh2sora/core/actor.lua"), include("kh2sora/core/mobview.lua")
local BossSpawn = include("kh2sora/core/bossspawn.lua")
include("kh2sora/sv_mobworld.lua")

local cvOn, cvLevel, cvLimit = GetConVar("kh2sora_feature_enemies"), GetConVar("kh2sora_enemy_level"), GetConVar("kh2sora_enemy_limit")
local cvAdmins, cvDebug, cvTools = GetConVar("kh2sora_enemy_admins"), GetConVar("kh2sora_debug_boss"), GetConVar("kh2sora_debug_tools")
local cvIgnore

local nameFeed -- (below)
local M, S -- the loaded cores; sv_boss.lua's KH2Sora.BossShare
local defs, handmade = {}, {}
local mobs, nMobs, nGhosts = {}, 0, 0 -- ent -> f; how many enemies, how many that are only there for a hold (haunts)
local spots = {} -- whom any of them may aim at in this tick: id -> { player, place }
local eyes, nEyes = {}, 0 -- every player in this tick: { player, place, d = u squared to the nearest enemy that is awake, f = that one }
local order = {} -- the enemies of this tick
local REST2, LOSE2, TO_CM -- u squared, KH cm in a unit
KH2Sora.MobOff = KH2Sora.MobOff or { think = false, send = false, fx = false }

local function on() return cvOn ~= nil and cvOn:GetBool() end
local function debug() return cvDebug ~= nil and cvDebug:GetBool() end
local function L(fmt, ...) KH2Sora.Log("MOB " .. fmt, ...) end
local function plyOf(f, id) local p = f.ply[id]; return IsValid(p) and p or nil end
local share = { mobs = mobs, L = L, debug = debug, plyOf = plyOf }
KH2Sora.MobShare = share

function KH2Sora.MobModules(m, need)
	need("kh2sora/core/bdxcall/mob.lua").install(m.BdxCall)
	m.MobRun = need("kh2sora/core/mobrun.lua")
	m.MobWorld = need("kh2sora/core/mobworld.lua")
	m.MobTalk = need("kh2sora/core/mobtalk.lua")
end
-- the kill feed knows an entity by its class only: the gamemode's own answer, but for ours the kind
function nameFeed()
	local gm = gmod and gmod.GetGamemode and gmod.GetGamemode()
	local was = gm and gm.GetDeathNoticeEntityName
	if not was or gm.kh2sora_mobnames then return end
	gm.kh2sora_mobnames = true
	function gm:GetDeathNoticeEntityName(e, ...)
		if type(e) ~= "string" and IsValid(e) and e.kh2sora_mob then
			local f = KH2Sora.MobFight(e)
			if f then return f.def.label end
		end
		return was(self, e, ...)
	end
end
local talk
local function load()
	S = KH2Sora.BossShare
	M = S.load()
	share.M, share.S = M, S
	talk = talk or M.MobTalk.new()
	TO_CM = M.Units.u_to_khcm(1)
	REST2, LOSE2 = M.Units.khcm_to_u(MobView.REST) ^ 2, M.Units.khcm_to_u(MobView.LOSE) ^ 2
	nameFeed()
end

-- ------------------------------------------------------------------ who may call them, which there are
local function adminsOnly(v) return BossSpawn.admins(tonumber(v) or -1, game.IsDedicated ~= nil and game.IsDedicated()) end
local function publishWho(v) SetGlobal2String("kh2sora_enemy_who", adminsOnly(v) and "admins" or "all") end
publishWho(cvAdmins and cvAdmins:GetString())
cvars.AddChangeCallback("kh2sora_enemy_admins", function(_, _, new) publishWho(new) end, "kh2sora_mob")
function KH2Sora.MobMay(ply)
	return not IsValid(ply) or ply:IsAdmin() or ply:IsListenServerHost() or game.SinglePlayer() or not adminsOnly(cvAdmins and cvAdmins:GetString())
end

local function defOf(name)
	if handmade[name] or defs[name] then return handmade[name] or defs[name] end
	if not MobGen.ROWS[name] then return nil, "no such kind" end
	local t, why = KH2Sora.BossShare.gen(name)
	if not t then return nil, why end
	local d
	d, why = MobGen.def(name, t)
	defs[name] = d
	return d, why
end
local function publish()
	local l = {}
	for _, n in ipairs(on() and MobGen.LIST or {}) do
		if KH2Sora.BossShare.has(n) then l[#l + 1] = n .. "=" .. MobGen.ROWS[n].label end
	end
	SetGlobal2String("kh2sora_enemy_list", table.concat(l, ";"))
end
function KH2Sora.MobRegister(name, def, row) handmade[name] = MobGen.adopt(name, def, row) end

-- ------------------------------------------------------------------ there and gone
function KH2Sora.MobFight(ent) return mobs[ent] end
function KH2Sora.MobOf(ent) return mobs[ent] and mobs[ent].mob or nil end
function KH2Sora.Mobs(ghosts)
	local out = {}
	for ent, f in pairs(mobs) do if ghosts or not f.ghost then out[ent] = f.mob end end
	return out
end

local function forget(ent)
	local f = mobs[ent]
	if not f then return nil end
	mobs[ent] = nil
	if f.ghost then nGhosts = nGhosts - 1 else nMobs = nMobs - 1 end
	if KH2Sora.MobLetGo then
		local ok, err = pcall(KH2Sora.MobLetGo, f)
		if not ok then L("ERROR let go: %s", tostring(err)) end
	end
	for id in pairs(f.hold or {}) do KH2Sora.BossUnhold(f.ply[id], "gone") end -- (what is left of it)
	return f
end
local function tell(...) -- another addon's error is not ours: one line, nothing of ours stops
	local ok, err = pcall(hook.Run, ...)
	if not ok then L("ERROR %s: %s", (...), tostring(err)) end
end
local function tellGone(ent, f) -- once for each
	if f.told then return end
	f.told = true
	tell("KH2Sora.MobGone", ent, f.name, IsValid(f.killer) and f.killer or nil, f.group)
end
local function drop(ent)
	local f = forget(ent)
	if not f then return end
	ent.kh2sora_done = true
	ent:Remove()
	tellGone(ent, f)
end
-- It is gone, but a player still flies in the hold it began (Rising Sun, core/mobrun.lua haunt): no enemy any more for anybody, but its script and its entity, which nobody sees, stay for
-- that hold: his client finds the hold and the next command by it (NW2Entity kh2sora_mob). f.ghost -> does it stay
local function haunts(ent, f)
	if f.leaves or not M.MobRun.haunt(f.mob) then return false end
	if not f.ghost then
		f.ghost = true
		nMobs = nMobs - 1; nGhosts = nGhosts + 1
		M.BossObj.fade(f.run.boss, 0, 0)
		tellGone(ent, f)
	end
	return true
end
hook.Add("EntityRemoved", "kh2sora_mob", function(ent) -- (the remover, a map cleanup)
	local f = ent.kh2sora_mob and forget(ent)
	if f then tellGone(ent, f) end
end)
local function dropAll()
	local all = {}
	for ent in pairs(mobs) do all[#all + 1] = ent end
	for _, ent in ipairs(all) do drop(ent) end
end
local LEAVE, LEAVE_MAX = 30, 300 -- KH2 frames: our own fade for a script without the act "leave" (DATA: all four have it, and it fades 30); the most that act may take (ours)
function KH2Sora.MobRemove(ent, how)
	local f = mobs[ent]
	if not f then return end
	if how ~= "leave" then return drop(ent) end
	if f.leaves then return end
	if M.BossObj.act_engine(f.run.boss, "leave") then f.leaves = LEAVE_MAX; return end
	f.leaves = LEAVE
	M.BossObj.fade(f.run.boss, 0, LEAVE)
end

local function posOf(ring, id)
	local s = spots[id]
	if not s then return nil end
	return M.Ring.from_gmod(ring, s[2].x, s[2].y, s[2].z)
end
local function guarded(ent, fn, ...) -- an error takes this one away, with one line
	local ok, r = pcall(fn, ...)
	if ok then return r end
	L("ERROR %s: %s", mobs[ent] and mobs[ent].name or "?", tostring(r))
	drop(ent)
end
share.guarded = guarded

local HEAR = 3000 -- u: 76 m (ours, GUESS)
local ears = {}
function KH2Sora.MobHears(ent)
	local f, out = mobs[ent], ears
	for i = #out, 1, -1 do out[i] = nil end
	if not f or KH2Sora.MobOff.fx then return out end
	local at = ent:GetPos()
	for _, p in ipairs(player.GetAll()) do
		-- (who was told that something begins must hear of its end: once near, always)
		if f.heard[p] or p:GetPos():DistToSqr(at) <= HEAR * HEAR then f.heard[p] = true; out[#out + 1] = p end
	end
	return out
end
-- u squared from its last KH2 frame's place (none yet: the entity's) to p
local function far2(f, p)
	local a = f.frame
	if a then return (a[1] - p.x) ^ 2 + (a[2] - p.y) ^ 2 + (a[3] - p.z) ^ 2 end
	return f.ent:GetPos():DistToSqr(p)
end
function KH2Sora.MobSees(f, ply)
	local id = ply:UserID()
	local s = spots[id]
	if f.hold and f.hold[id] and s then return true end -- (it has him, however far he flies)
	if not f.struck[id] and far2(f, s and s[1] == ply and s[2] or ply:GetPos()) > (f.sees[id] and LOSE2 or REST2) then return false end
	if KH2Sora.TownWorld and KH2Sora.TownApart(ply, f.ent) then return false end -- (another area of Twilight Town)
	return true
end
local TALK = 4000 -- KH cm: how far a shout is heard (GUESS: KH2's is the room)
local function near(a, b)
	if a == b then return true end
	local d = M.Units.khcm_to_u(TALK)
	return a.ent:GetPos():DistToSqr(b.ent:GetPos()) <= d * d and not (KH2Sora.TownWorld and KH2Sora.TownApart(a.ent, b.ent))
end
-- the ring of the boss fight that is on, with r u of a body round it | nil
local shutAt = {}
local function shut(r)
	local ring = S.ring()
	if not ring then return nil end
	shutAt.x, shutAt.y, shutAt.z, shutAt.r = ring.x, ring.y, ring.z, ring.r + r
	return shutAt
end

-- who was hit is safe from every other attack for a while, whichever enemy makes it (EXE; core/bossrun.lua SAFE): one record a player, D-MOB-271
local safe = {}
local function hurting(p)
	local now = p and p.GetMode and KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(p:GetMode())
	return S.HURT_MODES[now or ""] or false
end
local function agesafe()
	if next(safe) == nil then return end
	local who = {}
	for i = 1, nEyes do who[eyes[i][1]:UserID()] = eyes[i][1] end
	for id in pairs(safe) do if not who[id] then safe[id] = nil end end
	M.BossRun.age_targets(safe, FrameTime() * M.Clock.GFR_PER_SECOND, function(id) return hurting(who[id]) end)
end
share.safe = safe -- tests

-- is it (pos, u) in the ring of a boss's fight, with the body of this kind: no enemy may come there. sv_mobtown.lua asks before it makes a group
function KH2Sora.MobShut(pos, name)
	load()
	local d = defOf(name)
	local no = shut(M.Units.khcm_to_u(d and d.mob.r or 40))
	return no ~= nil and (pos.x - no.x) ^ 2 + (pos.y - no.y) ^ 2 < no.r ^ 2 and math.abs(pos.z - no.z) <= M.Ring.BAND
end
-- he is a boss's: his fighter now, or the winner in the end scene, who has no control (D-BOSS-71). No enemy sees him, hits him or offers him a command
function KH2Sora.MobSpares(p) return KH2Sora.BossFighter(p) ~= nil and KH2Sora.BossFighter(p) ~= false or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(p) ~= nil end

local function targets()
	cvIgnore = cvIgnore or GetConVar("ai_ignoreplayers")
	local none = cvIgnore ~= nil and cvIgnore:GetBool()
	for id in pairs(spots) do spots[id] = nil end
	nEyes = 0
	for _, p in ipairs(player.GetAll()) do
		nEyes = nEyes + 1
		local e = eyes[nEyes] or {}
		eyes[nEyes] = e
		e[1], e[2], e.d, e.f = p, p:GetPos(), math.huge, nil
		if not none and p:Alive() and not p:IsFlagSet(FL_NOTARGET) and p:GetObserverMode() == OBS_MODE_NONE and not p:InVehicle()
			and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) and not KH2Sora.MobSpares(p) then
			spots[p:UserID()] = e
		end
	end
	for i = nEyes + 1, #eyes do eyes[i] = nil end
end
-- every one's nearest player: f.near (u squared; one in another area of the town is none), and each player's nearest enemy that is awake
local function measure(list)
	local town = KH2Sora.TownWorld ~= nil
	for _, ent in ipairs(list) do
		local f = mobs[ent]
		if f then
			local near = math.huge
			for i = 1, nEyes do
				local e = eyes[i]
				local d = far2(f, e[2])
				if d < near and (not town or d > LOSE2 or not KH2Sora.TownApart(e[1], ent)) then near = d end
				if d < e.d and not f.rest and not f.wake then e.d, e.f = d, f end
			end
			f.near = near
		end
	end
end
-- who of them this one may aim at -> their ids | nil: the same as the last time
local function look(f)
	local sees, new = f.sees, false
	for id, s in pairs(spots) do
		local yes = KH2Sora.MobSees(f, s[1]) and s[1] or nil
		if sees[id] ~= yes then sees[id], new = yes, true end
	end
	for id in pairs(sees) do if not spots[id] then sees[id], new = nil, true end end
	if not new then return nil end
	local ids = {}
	for id, p in pairs(sees) do ids[#ids + 1] = id; f.ply[id] = p end
	table.sort(ids)
	return ids
end

function KH2Sora.MobSpawn(name, pos, yaw, by, opt)
	opt = opt or {}
	if not on() then return nil, "off" end
	local d, why = defOf(name)
	if not d then
		L("%s cannot be called: %s", tostring(name), tostring(why))
		return nil, "nobuild"
	end
	local costs = {}
	for _, f in pairs(mobs) do if not f.ghost then costs[#costs + 1] = f.cost end end
	if not MobCap.may(costs, d.cost, cvLimit and cvLimit:GetInt() or 50) then return nil, "full" end
	load()
	local ent = ents.Create("kh2sora_mob")
	if not IsValid(ent) then return nil, "place" end
	local room = pos + Vector(0, 0, 2) -- (a floor is not quite flat)
	if KH2Sora.MapHull({ start = room, endpos = room, mins = ent.HULL_MIN, maxs = ent.HULL_MAX }).StartSolid then
		ent.kh2sora_done = true
		ent:Remove()
		return nil, "place"
	end
	local wide = M.Units.khcm_to_u(d.mob.r or 40)
	local no = shut(wide)
	if no and (pos.x - no.x) ^ 2 + (pos.y - no.y) ^ 2 < no.r ^ 2 and math.abs(pos.z - no.z) <= M.Ring.BAND then
		ent.kh2sora_done = true
		ent:Remove()
		return nil, "ring"
	end
	local world, ring = KH2Sora.MobWorld(M.MobWorld, pos, function() return shut(wide) end, d.mob)
	ent.kh2sora_setup = true
	ent:SetBossName(name)
	ent:SetPos(pos)
	ent:SetAngles(Angle(0, yaw, 0))
	M.Ring.put(ent, ring)
	ent:SetModel(d.model)
	ent:Spawn()
	world.story = opt.story -- { [KH2's progress flag] = true }: what of the story has happened, for a script that asks (core/bdxcall/mob.lua); nil: nothing
	local f = { ent = ent, ring = ring, room = ring, since = {}, at = {}, heard = {}, sees = {}, struck = {}, upTill = 0, lone = 0, near = 0, pos = Vector(), ang = Angle(0, 0, 0), view = MobView.track(), name = name, group = opt.group, owner = by, cost = d.cost, def = d, ply = {}, clock = M.Clock.new(),
		send = M.BossClock.sender(), hist = M.BossClock.history(), balls = M.BossBody.new(d.hurt), wake = opt.delay and CurTime() + opt.delay or nil }
	targets() -- (its script begins with who is there)
	measure(order) -- (another one's tick may be running)
	local level = math.Clamp(math.floor(opt.level or cvLevel and cvLevel:GetInt() or 1), 1, 99)
	local ok, mob = pcall(M.MobRun.new, {
		def = d, level = level, ids = look(f) or {}, rng = math.random(0, 0x7FFFFFFF), world = world, registry = M.BdxCall, dir = -math.rad(yaw), debug = false,
		log = function(line) if debug() then L("%s %s", name, line) end end,
		pos = function(id) return posOf(ring, id) end,
		face = function(id) local p = plyOf(f, id); return p and p.GetYaw and -math.rad(p:GetYaw()) or nil end,
		star = function(id) local p = plyOf(f, id); return p ~= nil and KH2Sora.HurtStar ~= nil and KH2Sora.HurtStar(p) or false end,
		air = function(id) local p = plyOf(f, id); return p ~= nil and KH2Sora.InAir ~= nil and KH2Sora.InAir(p) or false end,
		hurting = function(id) return hurting(plyOf(f, id)) end,
		tgt = safe,
		form = function(h)
			local p = f.run and plyOf(f, M.BossFight.id_of(f.run.fight, h))
			return p and p.GetKS_form and p:GetKS_form() or 0
		end,
		turn = function(id)
			local p = plyOf(f, id)
			return M.Forms.param(p and p.GetKS_form and p:GetKS_form() or 0, "turnSpeed") or M.Params.turnSpeed.value
		end,
		held_step = function(id, ...) return S.heldStep(f, id, ...) end,
		-- (only the kind whose script asks whom he is locked on to: Rising Sun flies there first, DATA M_EX760.bdx)
		lock = d.mob.cmds and d.mob.cmds[M.BossCmd.GOES_ON] and function(id)
			local p = plyOf(f, id)
			local g = p and p.GetLockTarget and mobs[p:GetLockTarget()]
			if not g or g.ghost or not KH2Sora.MobUp(g.ent) then return nil end
			local x, y, z = M.BossObj.aim(g.run.boss)
			return M.Ring.from_gmod(ring, M.Ring.to_gmod(g.ring, x, y, z))
		end or nil,
	})
	if not ok then
		L("ERROR %s spawn: %s", name, tostring(mob))
		ent.kh2sora_done = true
		ent:Remove()
		return nil, "nobuild"
	end
	f.mob, f.run, mob.ent = mob, mob.run, ent
	mobs[ent], nMobs = f, nMobs + 1
	if f.wake then ent:SetNoDraw(true); ent:SetNotSolid(true) end
	if debug() then L("spawn %s level=%d hp=%d by=%d n=%d", name, level, M.MobRun.hp(mob), IsValid(by) and by:UserID() or 0, nMobs) end
	return ent
end

function KH2Sora.MobHolding(p)
	for _, f in pairs(mobs) do
		for id in pairs(f.hold or {}) do if f.ply[id] == p then return f end end
	end
	return nil
end

-- ------------------------------------------------------------------ each tick
local GLUE = { prize = true, shout = true }
local BODY_STEP = 2 -- u (as sv_boss.lua's)
local function hpVars(ent, f)
	local hp, max = M.MobRun.hp(f.mob)
	if hp == f.hp and max == f.hpMax then return end
	f.hp, f.hpMax = hp, max
	ent:SetBossHp(hp); ent:SetBossHpMax(max)
	ent:SetMaxHealth(max); ent:SetHealth(hp) -- (the enemy bar's server half asks this: sv_ehud.lua)
end

-- hit from far away, or by nobody: it is awake for AWAKE s and knows who it was. (What hit it has made him one it may aim at: MobRun.hit)
local function roused(f, now)
	local fight, hp = f.run.fight, M.MobRun.hp(f.mob)
	if f.hp and hp < f.hp then f.hitAt, f.upTill = now, now + MobView.AWAKE end
	for _, id in ipairs(fight.ids) do
		if not f.sees[id] and not f.struck[id] and M.BossFight.is_in(fight, id) then f.struck[id], f.hitAt, f.upTill = true, now, now + MobView.AWAKE end
	end
	if now >= f.upTill and next(f.struck) then
		for id in pairs(f.struck) do
			f.struck[id] = nil
			f.sees[id] = f.sees[id] or true -- (look() finds that he is out of its sight, and says so)
		end
	end
end
-- may its script stand still now: it has been shown, on the ground (one that flies for good: in the air, not thrown), nothing begun, in its idle motion (0; after IDLE frames without it in any)
local function calm(f)
	local b = f.run.boss
	local up = M.BossObj.is_air(b) and not (f.def.mob.fly and b.flying and not b.flying.stop and not M.BossObj.in_air(b))
	if not f.frame or f.leaves or f.hold and next(f.hold) or M.MobRun.state(f.mob) ~= "on" or up or b.root_air or b.attach or next(f.run.fight.attacks) then return false end
	return b.motion.slot == 0 and b.motion.blend <= 0 and not b.act_th or f.lone > MobView.IDLE
end
local function rests(f, now)
	if f.near <= LOSE2 or now < f.upTill or f.leaves or f.hold and next(f.hold) then
		f.lone, f.rest = 0, false
	elseif not f.rest and calm(f) then
		f.rest, f.fromPos, f.fromYaw = true, nil, nil
	end
	return f.rest
end
-- every how many KH2 frames its place is sent
local function stepOf(f, now)
	local sure = f.hold ~= nil and next(f.hold) ~= nil or f.hitAt ~= nil and now < f.hitAt + 1
	local want = sure and 1 or MobView.rate(math.sqrt(f.near) * TO_CM)
	-- (a client's clock takes the way between two places for his line's, core/bossclock.lua: with every 4th place alone it would show all of them later)
	for i = 1, want > 1 and nEyes or 0 do if eyes[i].f == f then want = 1 end end
	return MobView.step(f.view, want, sure)
end

-- the order inside a KH2 frame is sv_boss.lua think's; what is a fight's (scene, ring, floor, blades, orbs, end) is not here
local function think(ent, f, now)
	local run, mob, off = f.run, f.mob, KH2Sora.MobOff
	roused(f, now)
	local ids = look(f)
	if ids then M.MobRun.players(mob, ids) end
	f.send.step = stepOf(f, now)
	f.send.off = off.send
	if off.send then f.send.fresh = true end -- (a new count when it is sent again)
	M.BossRun.begin_tick(run)
	local n, ONE = M.BossRun.due(f.clock, FrameTime()), 1 / M.Clock.GFR_PER_SECOND
	if off.think or rests(f, now) then n = 0 end
	for i = 1, n do
		local ft = now - (f.clock.frac + n - i) * ONE + ONE -- this KH2 frame's server time
		f.stamp = ft
		local evs = M.MobRun.frame(mob)
		for _, e in ipairs(evs) do
			if GLUE[e[1]] then
				if e[1] == "shout" then M.MobTalk.push(talk, mob, e[2], e[3]) end
				tell("KH2Sora.MobEvent", ent, mob, e, ft)
			end
		end
		if not off.fx then S.sendEvents(ent, run, evs, ft) end
		S.sendFade(ent, run.boss, ft)
		local was, p = f.frame, S.placeOf(f.ring, run.boss)
		local warped, snapped, e = S.sendPlace(ent, f.send, f.hist, ft, p, was)
		MobView.placed(f.view, p[1], p[2], p[3], p[4])
		f.lone = f.lone + 1
		local ox, oy, oz = M.BossRun.body_gmod(M.BossObj.body_off(run.boss))
		local o = f.off -- (never changed: the frames it stays the same share it)
		if not o or o[1] ~= ox or o[2] ~= oy or o[3] ~= oz then o = { ox, oy, oz }; f.off = o end
		e.body = o
		e.hurt = f.balls and M.BossBody.frame(f.balls, run.boss) or nil
		f.fromPos, f.fromYaw = not warped and was or nil, not snapped and was and was[4] or nil
		f.frame = p
		if KH2Sora.MobHoldFrame then KH2Sora.MobHoldFrame(f, evs, ft) end
		local rec = M.BossDraw.anchor(run.boss.def, f.drawrec, M.BossDraw.now(run.boss), ft)
		if rec then f.drawrec = rec; S.setRec(ent, rec) end
		if not f.leaves then
			for _, h in ipairs(M.MobRun.hits(mob)) do KH2Sora.MobAttack(f, h) end
			for _, s in ipairs(M.MobRun.strikes(mob)) do KH2Sora.MobOwnStrike(f, s) end
		end
		KH2Sora.MobBlades(f)
		M.BossRun.end_frame(run)
		if f.leaves then f.leaves = f.leaves - 1 end
		if M.MobRun.state(mob) == "gone" and not haunts(ent, f) or f.leaves and f.leaves < 0 then
			S.flushEvents(ent)
			return drop(ent)
		end
	end
	S.flushEvents(ent)
	if KH2Sora.MobHoldTick then KH2Sora.MobHoldTick(f) end
	hpVars(ent, f)
	local b = run.boss
	if f.frame and not (f.rest and f.rested) then
		local x, y, z, yaw = f.frame[1], f.frame[2], f.frame[3], f.frame[4]
		local a, fp, fy = f.clock.frac, f.fromPos, f.fromYaw
		if fp then x, y, z = fp[1] + (x - fp[1]) * a, fp[2] + (y - fp[2]) * a, fp[3] + (z - fp[3]) * a end
		if fy then yaw = fy + M.BossDraw.yaw_delta(fy, yaw) * a end
		local to, turn = f.pos, f.ang
		to.x, to.y, to.z, turn.y = x, y, z, yaw
		ent:SetPos(to) -- (the engine copies both)
		ent:SetAngles(turn)
	end
	f.rested = f.rest
	local still = f.leaves or M.MobRun.state(mob) ~= "on" -- nobody's target any more, and in nobody's way
	local bits = M.BossObj.body_bits(b)
	if still then bits = bit.bor(bits, Actor.NOLOCK, Actor.NOAUTO, Actor.NOBODY) end
	if bits ~= f.bits then f.bits = bits; ent:SetBodyBits(bits) end
	if still and not f.still then f.still = true; ent:SetNotSolid(true) end
	b.warped = false
	local ox, oy, oz = M.BossRun.body_gmod(M.BossObj.body_off(b))
	local lo = f.body
	if not lo or math.abs(lo[1] - ox) + math.abs(lo[2] - oy) + math.abs(lo[3] - oz) > BODY_STEP then
		f.body = { ox, oy, oz }
		local d = Vector(ox, oy, oz)
		ent:SetCollisionBounds(ent.HULL_MIN + d, ent.HULL_MAX + d)
	end
end

-- Whoever sees a player whom an enemy flies about (Rising Sun) needs that enemy too: he is drawn on its clock (cl_boss.lua BossHold), and an entity out of a client's sight stands still there
hook.Add("SetupPlayerVisibility", "kh2sora_mob", function()
	for ent, f in pairs(mobs) do
		if f.hold and next(f.hold) and IsValid(ent) then
			for id in pairs(f.hold) do
				local p = f.ply[id]
				if IsValid(p) and p:GetNW2Int("kh2sora_capwalk", 0) == 2 then AddOriginToPVS(ent:GetPos() + Vector(0, 0, 40)) end
			end
		end
	end
end)

hook.Add("Think", "kh2sora_mob", function()
	if nMobs + nGhosts == 0 then return end
	if not on() then return dropAll() end
	targets()
	local now, list = CurTime(), order
	for i = #list, 1, -1 do list[i] = nil end
	for ent in pairs(mobs) do list[#list + 1] = ent end -- (they come and go meanwhile)
	measure(list)
	agesafe()
	for _, ent in ipairs(list) do
		local f = mobs[ent]
		if f and f.wake and now >= f.wake then
			f.wake = nil
			ent:SetNoDraw(false)
			ent:SetNotSolid(false)
		end
		if f and not f.wake then guarded(ent, think, ent, f, now) end
		local ring = mobs[ent] and S.ring() -- (a boss fight began round it, or its script put it in there: it leaves)
		if ring and (f.ent:GetPos().x - ring.x) ^ 2 + (f.ent:GetPos().y - ring.y) ^ 2 < (ring.r - 1) ^ 2 and math.abs(f.ent:GetPos().z - ring.z) <= M.Ring.BAND then KH2Sora.MobRemove(ent, "leave") end
	end
	if #talk > 0 then
		local hear = {}
		for _, f in pairs(mobs) do hear[#hear + 1] = f.mob end
		for _, d in ipairs(M.MobTalk.due(talk, hear, math.random, near)) do
			M.MobRun.listen(d[1], d[2], d[3])
			local f = mobs[d[1].ent]
			if f then f.upTill = math.max(f.upTill, now + MobView.AWAKE) end -- (it answers, also where it rested)
		end
	end
end)

cvars.AddChangeCallback("kh2sora_feature_enemies", function(_, _, new)
	if tonumber(new) ~= 1 then dropAll(); L("off") end
	publish()
end, "kh2sora_mob")
publish()

-- ------------------------------------------------------------------ debug (kh2sora_debug_tools 1, host only)
-- kh2sora_dbg_mob <kind | test> [how many]: round the place he looks at, facing him; test = core/bosstest.lua's     kh2sora_dbg_mob_clear
local function tools(p) return cvTools ~= nil and cvTools:GetBool() and (not IsValid(p) or p:IsListenServerHost() or game.SinglePlayer()) end
concommand.Add("kh2sora_dbg_mob", function(p, _, args)
	if not tools(p) then return end
	p = IsValid(p) and p or player.GetAll()[1]
	if not IsValid(p) then return end
	if args[1] == "test" and not handmade.test then KH2Sora.MobRegister("test", include("kh2sora/core/bosstest.lua").mob()) end
	-- where he looks, 280 u away at most, and down to the ground there (his view may still be up after a lock-on)
	local at, me, eye = p:GetEyeTrace().HitPos, p:GetPos(), p:EyePos()
	if (at - eye):Length() > 280 then
		at = eye + p:GetAimVector() * 280
		local down = KH2Sora.MapLine({ start = at, endpos = at - Vector(0, 0, 1000) }, p)
		if down.Hit and not down.StartSolid then at = down.HitPos end
	end
	for i = 1, math.Clamp(tonumber(args[2]) or 1, 1, MobCap.HEADS) do
		local r, w = 60 * math.sqrt(i - 1), i * 2.4
		local q = at + Vector(math.cos(w) * r, math.sin(w) * r, 16) -- (over a slope: it falls onto it)
		local ent, why = KH2Sora.MobSpawn(args[1] or "shadow", q, math.deg(math.atan2(me.y - q.y, me.x - q.x)), p)
		if not ent then L("dbg %d of them: %s", i - 1, why) break end
	end
end)
concommand.Add("kh2sora_dbg_mob_clear", function(p) if tools(p) then dropAll() end end)
