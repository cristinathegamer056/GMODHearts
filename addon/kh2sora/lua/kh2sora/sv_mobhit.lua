-- Heartless and Nobodies: every hit on one and by one (plan T4's file; sv_mob.lua runs them and calls these). Loaded after sv_mob.lua.
--   KH2Sora.MobCanHit(ply, ent), KH2Sora.MobTakeHit(ent, ply, row, attack, kh2, boost, ball, atkp) -> immune | nil     what BossCanHit / BossTakeHit answer for it
--   KH2Sora.MobUp(ent) -> bool        it is there and not beaten, now: sh_target.lua IsDead (somebody may have killed it a moment ago, in the same tick)
--   KH2Sora.MobHurt(ent, dmginfo)     GMod's own damage (guns, explosions)     KH2Sora.MobHp(damage) -> KH2 HP it takes
--   KH2Sora.MobCatch(ent, row, swirl, centre)     the hit that just landed was a whirl (reaction 5: Magnet, Magnet Burst, Master Form) by this atkp row, whose ks1 / ks2 are
--       the hold radii: it is drawn to centre() (a place, u) in KH2's own motion until centre() is nil. Nothing if a reaction pattern of its own forbids it
--   KH2Sora.MobAttack(f, h)           its attack h (core/mobrun.lua hits) on a player     KH2Sora.MobOwnStrike(f, s)     a reaction command's blow that a player owns
--   KH2Sora.MobNear(ply, list) -> list     (sv_boss.lua BossNear asks it) with the enemies near him whose body a motion has drawn away from their place
--   KH2Sora.MobBlades(f)              after each of its KH2 frames: the Keyblade of whom it holds (Cyclone, Wind Dance: gen captures[slot].blade) hits every enemy it meets
--   KH2Sora.MobGuards(ent, balls) -> g | nil     the guards on its body that are up (core/bossobj.lua guards; Large Body's belly): { { x, y, z, r, h } .. } in units,
--       .face = { x, y }, .at = its place; balls = what BossBalls gave the caller (so where, and when, he saw it) | nil = now
--   KH2Sora.MobScriptAttack(f, ply, ev)     its event { "pattack", atkp, r, x, y, z[, h], frames, r0, h0 }: an attack of ply's that its script makes (Samurai's duel, atkp 619) hits every enemy near
-- f = KH2Sora.MobFight's record; f.killer = the player who beat it | nil
if not SERVER then return end
KH2Sora = KH2Sora or {}
local Difficulty = include("kh2sora/core/difficulty.lua")
local Actor = include("kh2sora/core/actor.lua")
local React, Strike = include("kh2sora/core/react.lua"), include("kh2sora/core/strike.lua")
local MobGuard, Guard = include("kh2sora/core/mobguard.lua"), include("kh2sora/core/guard.lua")
local share = KH2Sora.MobShare -- { mobs, M, S, L, debug, plyOf, guarded }: sv_mob.lua's own (M, S once the first is called)
local mobs, L = share.mobs, share.L
local cvScale, cvDiff = GetConVar("kh2sora_hp_scale"), GetConVar("kh2sora_enemy_difficulty")
local function difficulty() return cvDiff and cvDiff:GetInt() or Difficulty.STANDARD end

function KH2Sora.MobUp(ent)
	local f = mobs[ent]
	return f ~= nil and not f.wake and not f.leaves and share.M.MobRun.state(f.mob) == "on"
end
-- its script has it out of reach (flag 3; a Shadow flat on the floor): no attack looks at it (EXE, asked by EXE before anything else),
-- so nothing of one is used up on it either: what is still there when it comes up hits it
local function away(f) return share.M.BossObj.check_flag(f.run.boss, 3) end
function KH2Sora.MobCanHit(ply, ent)
	return KH2Sora.MobUp(ent) and not away(mobs[ent]) and IsValid(ply) and ply:Alive() and not KH2Sora.BossFighter(ply)
end

local function word(f, off) local M = share.M; local a = f.run.fight.sheet_addr; return a and M.BdxVM.peek(f.run.vm, a + off) or 0 end
-- KH2 damage on it, everything counted in. ply nil: nobody's
-- What it says to it (EXE): of its own bank cue 0 or 1 in turn, 2 more for a blow that throws it (group 4, also when its script then refuses the blow); one it is
-- immune to and one without a reaction: nothing. At it, on the clients who hear it (cl_bosssnd.lua)
local CRY = { [1] = 0, [3] = 0, [5] = 0, [4] = 2 }
local function strike(f, ply, dmg, row, o)
	local M = share.M
	local n = f.run.fight.hits_n or 0
	if IsValid(ply) then f.ply[ply:UserID()] = ply end
	if M.MobRun.hit(f.mob, IsValid(ply) and ply:UserID() or nil, dmg, row, o) then
		f.killer = IsValid(ply) and ply or nil
		if share.debug() then L("beaten %s by=%d", f.name, IsValid(ply) and ply:UserID() or 0) end
	end
	local cue = CRY[M.BossObj.REACT_GROUP[row.react or 0] or row.react or 0]
	if cue and not o.immune and f.def.seb and (f.run.fight.hits_n or 0) > n then -- (it did count)
		local p = f.run.boss.pos
		f.cries = (f.cries or -1) + 1
		share.S.queueFx(f.ent, f.run, { { "se", f.def.seb * 1000 + cue + f.cries % 2, p.x, p.y, p.z } }, CurTime())
	end
end
-- a player's Keyblade, spell, Limit: sv_boss.lua takeHit's sum with Sora's own numbers of every day, then KH2's difficulty, then his Boosts (EXE)
local function takeHit(f, ply, row, attack, boost, ball, atkp)
	local M, run = share.M, f.run
	f.reacts = 0
	if away(f) or M.MobRun.star(f.mob) then return true end -- (its own command's blow; its script lets nothing hurt it: 1,91)
	local a, el = run.fight.sheet_addr, row.res_el or row.element or 0
	local resA, resB = a and M.BossFight.peek8(run.vm, a + 0x1A8 + el) or nil, a and M.BossFight.peek8(run.vm, a + 0x1AE) or nil
	local dmg = M.SoraLevel.to_boss(row.power or 0, nil, attack, word(f, 0x18C), row.stat == 1, resA, resB, row.str_add, M.BossFight.bounds(run.fight))
	dmg = Difficulty.on_enemy(dmg, difficulty())
	if boost then dmg = boost(dmg) end
	local immune = (resA or 100) * (resB or 100) == 0 or nil
	local hurt = f.balls and f.balls.rows[ball or 0]
	f.reacts = not immune and M.BossObj.patn_rewrite(run.boss, row.react or 0) or 0 -- (as it is before the hit; for MobCatch)
	strike(f, ply, dmg, row, { arg = hurt and hurt.arg or 0, immune = immune, atkp = atkp })
	if share.debug() then L("hit %s by=%d dmg=%d hp=%d", f.name, ply:UserID(), dmg, (M.MobRun.hp(f.mob))) end
	return immune
end
function KH2Sora.MobTakeHit(ent, ply, row, attack, _, boost, ball, atkp)
	if not KH2Sora.MobCanHit(ply, ent) then return nil end
	return share.guarded(ent, takeHit, mobs[ent], ply, row, attack, boost, ball, atkp)
end
-- ------------------------------------------------------------------ the whirl (KH2's action TORNADO)
-- EXE: motion 20 (hit from the front) or 21, the hold radius rolled between the row's two numbers, and an action of its own; its step EXE every 2 frames
-- (core/react.lua catch_vel: from the middle of its push body EXE to the attack's place); it faces that place (21: away from it, EXE). The attack over
-- (EXE): up to 20 cm a frame upwards by chance, the fall, motion 4 with blend 8 (EXE), and it lands as from any fall. The last whirl counts.
-- Our action for it is the fly (no gravity, no floor snap, core/bossobj.lua) with a velocity set anew each tick; whatever gives it another action (a blow) ends the whirl
-- A script that says "this hit is done with" (syscall 2,15; Large Body's does it for Magnet) has answered it itself: no whirl (run.hit_done, core/bossrun.lua hit_boss).
-- One that flew when it was caught whirls as action 0xF: over, it flies on in the air (EXE: action 5 and motion 0 with blend 8), no hop and no fall
local CATCH = { 20, 21 }
local FREE_SLOT, FREE_BLEND = 4, 8
local FLY_SLOT, FLY_BLEND = 0, 8 -- (EXE DAT EXE)
local whirls = {} -- f -> true
local function middle(f) -- its push body, boss space
	local o, r = f.run.boss, f.def.mob
	return o.pos.x, o.pos.y - (r.ph or 0), o.pos.z
end
local function toward(f, at) -- boss space, from its middle
	local x, y, z = share.M.Ring.from_gmod(f.ring, at.x, at.y, at.z)
	local mx, my, mz = middle(f)
	return x - mx, y - my, z - mz
end
local function whirl(f, at)
	local M, c, o = share.M, f.caught, f.run.boss
	local dx, dy, dz = toward(f, at)
	local vx, vy, vz = React.catch_vel(dx, -dy, dz, c.hold, c.swirl) -- (its y goes up)
	o.vel, c.fly.vy = { vx, vz }, -vy
	if dx ~= 0 or dz ~= 0 then
		local s = c.away and -1 or 1
		M.BossObj.set_dir(o, dx * s, 0, dz * s)
	end
end
local function caught(f, row, swirl, centre)
	local M, o, at = share.M, f.run.boss, centre()
	if f.reacts ~= 5 or f.run.hit_done then return end
	-- its attack may be over in the very step of the hit: KH2 whirls it all the same and the next step sets it free (EXE case 5 asks nothing). Without a motion of it one that
	-- floats (Neoshadow, 205: range 3, a loop) stayed in the air: its script waits for the ground (2026-12-28)
	local dx, _, dz = 0, 0, 0
	if at then dx, _, dz = toward(f, at) end
	local lo, hi = row.ks1 or 0, row.ks2 or 0
	if o.attach then M.BossObj.detach(o) end -- (EXE: EXE)
	local again, flew = f.caught and o.flying == f.caught.fly, nil
	if again then flew = f.caught.flew -- (it is still one that flew, or not)
	elseif f.def.mob.fly and (o.flying or o.motion.on[24]) then flew = o.flying and o.flying.k or 1 end
	local away = at ~= nil and o.dirv[1] * dx + o.dirv[3] * dz <= 0 -- (the hit goes the other way than d)
	o.late = true
	M.BossObj.motion_start(o, CATCH[away and 2 or 1], 0, 0)
	o.late = nil
	M.BossObj.fly(o, 0, 0, 0, 0, 1)
	o.flying.own = flew or false -- (a blow or a grab that ends the whirl asks it: core/bossobj.lua own_fly)
	f.caught = { hold = lo + (hi - lo) * math.random(), swirl = swirl or 0, centre = centre, away = away, fly = o.flying, flew = flew }
	whirls[f] = true
	if at then whirl(f, at) end
	if share.debug() then L("whirl %s r=%.0f", f.name, f.caught.hold) end
end
function KH2Sora.MobCatch(ent, row, swirl, centre)
	local f = mobs[ent]
	if f and not f.wake and not f.leaves then share.guarded(ent, caught, f, row, swirl, centre) end
end
local function keep(f)
	local M, o, c = share.M, f.run.boss, f.caught
	if o.flying ~= c.fly then f.caught = nil return end
	local at = c.centre()
	if at then return whirl(f, at) end
	f.caught = nil
	if c.flew then
		o.flying.k = c.flew
		return M.BossObj.motion_start(o, FLY_SLOT, FLY_BLEND, 0)
	end
	M.BossObj.sysjump(o, math.random() * M.Params.catchPop.value)
	M.BossObj.motion_change(o, FREE_SLOT, FREE_BLEND)
end
hook.Add("Tick", "kh2sora_mobhit", function()
	for f in pairs(whirls) do
		if mobs[f.ent] == f and f.caught then share.guarded(f.ent, keep, f) end
		if mobs[f.ent] ~= f or not f.caught then whirls[f] = nil end
	end
end)

-- ------------------------------------------------------------------ its own guard (core/mobguard.lua)
-- the balls are in boss space, KH cm; f.hist's entries keep them (MobBlades), so that whoever swings meets the guard that he saw: balls.seen = the entry BossBalls looked at,
-- balls.yaw = the facing then. Without them (sv_boss.lua gives them once it does): the newest ones, moved to where he saw it
function KH2Sora.MobGuards(ent, balls)
	local f = mobs[ent]
	if not f or not f.hist then return nil end
	local e = balls and balls.seen or f.hist[#f.hist]
	local list = e and e.guards
	if not list then return nil end
	local M, at, d = share.M, balls and balls.place or Vector(e.x, e.y, e.z), nil
	d = balls and balls.seen and Vector(0, 0, 0) or at - Vector(e.x, e.y, e.z)
	local yaw = math.rad(balls and balls.yaw or e.yaw)
	local g = { at = at, face = { x = math.cos(yaw), y = math.sin(yaw) } }
	for i, b in ipairs(list) do
		local x, y, z = M.Ring.to_gmod(f.ring, b.x, b.y, b.z)
		g[i] = { x = x + d.x, y = y + d.y, z = z + d.z, r = M.Units.khcm_to_u(b.r), h = b.h and M.Units.khcm_to_u(b.h) or nil, atkp = b.atkp }
	end
	return g
end
-- a player's swing (its sphere at { x, y, z, r[, h] }, units; refself = its row's RefactSelf) met that guard: the element which the guard's own row names, at the guard's rim toward
-- the blade (EXE: owner's file, key bit 0x10; DATA atkp 210 EffectOnHit 4, M_EX050.a.us 11 with its sound). A swing that does not go on has shown its spark with that
-- (its flag 0x80), so system.13 is not drawn beside it (EXE) -> bool: it is
function KH2Sora.MobGuardSpark(ent, balls, from, at, refself)
	local f, g = mobs[ent], KH2Sora.MobGuards(ent, balls)
	if not f or not g then return true end
	local M = share.M
	local _, i = MobGuard.stops(g, g.face, { x = from.x - g.at.x, y = from.y - g.at.y }, at)
	local b = g[i or 1]
	local row = b and b.atkp and M.BossHits.row(f.def.tables.atkp, b.atkp, 0)
	if not row or (row.effect or 0) < 1 then return true end
	local x, y, z = at.x - b.x, at.y - b.y, at.z - b.z
	local l = math.sqrt(x * x + y * y + z * z)
	if l < 1e-3 then x, y, z, l = g.face.x, g.face.y, 0, 1 end
	local k = b.r / l
	share.S.queueFx(ent, f.run, { { "hit", M.BossFxNet.MET + row.effect, f.run.boss.handle, b.x + x * k - g.at.x, b.y + y * k - g.at.y, b.z + z * k - g.at.z, 0 } }, CurTime())
	return refself == 2
end
-- a gun from the front does not get past it either, as a swing does not (user's plan, D-MOB-243); an explosion, fire and all that no Guard of Sora's stops does. The way of the
-- bullet: from who shot (or the thing that flew) through the place it struck, and as far again as its body is deep
local THROUGH = 200 -- u
local function gunMet(ent, dmg, by)
	local g = KH2Sora.MobGuards(ent)
	if not g or not Guard.blockable(dmg:GetDamageType(), IsValid(by)) then return false end
	local inf = dmg.GetInflictor and dmg:GetInflictor()
	local own = IsValid(inf) and inf ~= by and not (inf.IsWeapon and inf:IsWeapon()) and inf or nil
	local a = own and own:GetPos() or by.GetShootPos and by:GetShootPos() or by:GetPos()
	local b = dmg.GetDamagePosition and dmg:GetDamagePosition()
	if not b or b.x == 0 and b.y == 0 and b.z == 0 then b = Actor.point_at(ent, ent:GetPos()) end -- (nobody said where)
	local x, y, z = b.x - a.x, b.y - a.y, b.z - a.z
	local k = THROUGH / math.max(math.sqrt(x * x + y * y + z * z), 1e-3)
	return (MobGuard.line(g, g.face, { x = a.x - g.at.x, y = a.y - g.at.y }, a, { x = b.x + x * k, y = b.y + y * k, z = b.z + z * k }))
end

-- ------------------------------------------------------------------ GMod's own damage
-- as many KH2 HP as health of a Sora's (kh2sora_hp_scale), at least 1; no Defense, no difficulty (ours, D-MOB-5). A player's makes it flinch as a light hit of KH2's does
-- (reaction 3 without its push), so what a script has made proof against that stays so; not again within FLINCH: a machine gun would hold it still for ever (D-MOB-34)
local FLINCH = 0.5 -- s: 30 KH2 frames (GUESS)
local SHOT, NOTHING = { react = 3, ks1 = 0, ks2 = 0 }, {}
function KH2Sora.MobHp(n) return math.max(1, math.floor(n / share.M.Damage.to_gmod(1, cvScale and cvScale:GetFloat() or 1) + 0.5)) end
local function whose(by) -- the player behind it: he, who drives it, who threw it | nil
	if not IsValid(by) then return nil end
	if by:IsPlayer() then return by end
	local p = by.IsVehicle and by:IsVehicle() and by.GetDriver and by:GetDriver() or by.GetPhysicsAttacker and by:GetPhysicsAttacker(5) or nil
	return IsValid(p) and p:IsPlayer() and p or nil
end
function KH2Sora.MobHurt(ent, dmg)
	local f = mobs[ent]
	if not KH2Sora.MobUp(ent) or away(f) then return end
	local by, n = dmg:GetAttacker(), dmg:GetDamage()
	if n <= 0 or IsValid(by) and by.kh2sora_boss then return end
	local ply = whose(by)
	if ply and KH2Sora.BossFighter(ply) then return end
	if gunMet(ent, dmg, by) then
		if share.debug() then L("guard %s stops a gun by=%d", f.name, ply and ply:UserID() or 0) end
		return
	end
	local now = CurTime()
	local flinch = ply and now >= (f.flinch or 0)
	if flinch then f.flinch = now + FLINCH end
	share.guarded(ent, strike, f, ply, KH2Sora.MobHp(n), flinch and SHOT or NOTHING, {})
end

-- the enemies near ply whose body a motion has drawn away from their place: a sweep round the place alone could miss them. (Its box goes with the body, sv_mob.lua; the
-- engine's own search may still ask the place.) Most have none, and nobody asks for the far ones
local OFF, NEAR = 16, 3000 -- u from its place; KH cm from him (a lock-on ends at 1500; GUESS)
function KH2Sora.MobNear(ply, list)
	local at, far, has = nil, nil, nil
	for ent, f in pairs(mobs) do
		local b = f.body
		if b and b[1] * b[1] + b[2] * b[2] + b[3] * b[3] > OFF * OFF and KH2Sora.MobUp(ent) then
			if not has then
				at, far, has = ply:GetPos(), share.M.Units.khcm_to_u(NEAR) ^ 2, {}
				for _, e in ipairs(list) do has[e] = true end
			end
			if not has[ent] and at:DistToSqr(ent:GetPos() + Vector(b[1], b[2], b[3])) <= far then list[#list + 1] = ent end
		end
	end
	return list
end

-- ------------------------------------------------------------------ its hits
-- who has not Sora's body has no reaction of KH2's: the first speed of the row's push or blow, once (as sv_hurt.lua's repel)
local function shove(f, p, row)
	local plan = React.plan(row)
	local out, up = Strike.first_speed(plan)
	if not plan or out == 0 and up == 0 then return end
	local a, b, k = f.ent:GetPos(), p:GetPos(), share.M.Units.khcm_to_u(1) * share.M.Clock.GFR_PER_SECOND
	local x, y = b.x - a.x, b.y - a.y
	local l = math.sqrt(x * x + y * y)
	if l < 1e-3 then x, y, l = 1, 0, 1 end
	p:SetVelocity(Vector(x / l * out * k, y / l * out * k, up * k))
end
-- A held one's Keyblade that guards (a window of atkp 122, Type 2, in his half of the command: Large Body's 252): its own blow (Type 0) meets that before it looks at a body, his
-- or anybody's (EXE). BossRun.report_block answers as for any Guard, with who made it: by = { id, atkp } (Large Body's script asks for row 122 there, and holds
-- him on). Unless its row goes on (RefactSelf 2) that attack hits nobody any more (flag 0x40). Once a KH2 frame, whoever asks first
local function guardHeld(f)
	local M, run = share.M, f.run
	if f.guardN == run.frames or not M.BossRun.blade_held(run) then return end
	f.guardN = run.frames
	local o, atkp = run.boss, f.def.tables.atkp
	for _, id in ipairs(run.fight.ids) do
		local h = M.BossFight.handle(run.fight, id)
		local p = run.proxies[h]
		local wins = p and p.capture and M.BossFight.is_in(run.fight, id) and p.motions[p.capture_slot].blade
		if wins and run.world.obj(h) then
			local m, who = p.motion, { facing = M.BossObj.facing(p), x = p.pos.x, y = p.pos.y, z = p.pos.z }
			local at = math.floor(m.blend > 0 and m.t0_gfr or m.t)
			for _, w in ipairs(wins) do
				local guard = w.atkp == MobGuard.HELD and MobGuard.window(who, w, at) or nil
				for _, r in ipairs(guard and guard[1] and M.BossFight.attacks_live(run.fight) or {}) do
					local row = M.BossHits.row(atkp, r.atkp_row, r.sub) or {}
					if r.motion and not r.met_guard and MobGuard.clash(guard, who, r.shapes, { x = o.pos.x, z = o.pos.z }, row) then
						r.met_guard = row.refself ~= 2
						M.BossRun.report_block(run, r, id, { interval = row.interval or 0, by = { id = id, atkp = w.atkp } }, "window")
						local q = share.plyOf(f, id)
						if q and KH2Sora.QueueSpark then KH2Sora.QueueSpark(q, f.ent:GetPos().x - q:GetPos().x, f.ent:GetPos().y - q:GetPos().y) end
						if share.debug() then L("atk %s meets the guard of %d row=%d by=%d", f.name, id, r.atkp_row, w.atkp) end
					end
				end
			end
		end
	end
end
-- its attack on a player: sv_boss.lua hurt's way with his everyday Defense, no armour (D-MOB-6), and KH2's difficulty
function KH2Sora.MobAttack(f, h)
	local M, S = share.M, share.S
	guardHeld(f)
	local p, run = share.plyOf(f, h.id), f.run
	-- (what changed since the tick began: he is beaten, or a boss's ring closed round him, or he has just won against one)
	if not p or not p:Alive() or KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0 or KH2Sora.MobSpares(p) then return end
	if h.r and h.r.met_guard then return end -- (it met a held one's Keyblade in this frame: guardHeld)
	local row = M.BossHits.row(f.def.tables.atkp, h.row, h.sub or h.r and h.r.sub or 0) or {}
	local kh2 = M.BossHits.damage(row.power or 0, { str = word(f, 0x188), max = word(f, 0x198), min = word(f, 0x19C) }, M.Params.soraDef.value)
	kh2 = Difficulty.on_player(kh2, difficulty())
	local sp = h.pos or h.r and h.r.shape and h.r.shape.pos
	local at = sp and Vector(M.Ring.to_gmod(f.ring, sp[1], sp[2], sp[3])) or nil
	local dmg = DamageInfo()
	dmg:SetAttacker(f.ent); dmg:SetInflictor(f.ent)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetDamage(M.Damage.to_gmod(kh2, cvScale and cvScale:GetFloat() or 1))
	dmg:SetDamagePosition(at or p:GetPos() + Vector(0, 0, 36))
	local ba = M.BossHits.bracket(f.ent, row, M.BossHits.guard_from(h.r, at))
	if h.refused or KH2Sora.TownPassing and KH2Sora.TownPassing(p) then ba.refused = true
	else
		local plain = not KH2Sora.IsSora(p) and p:Health() + p:Armor()
		KH2Sora.BossAtk = ba
		local ok, err = pcall(p.TakeDamageInfo, p, dmg)
		KH2Sora.BossAtk = nil
		if not ok then L("ERROR hurt: %s", tostring(err)) end
		if plain and p:Alive() and p:Health() + p:Armor() < plain then shove(f, p, row) end -- (not one whom nothing can hurt)
	end
	local stopped = ba.blocked or ba.refused and "invuln" or nil
	if not ba.blocked then S.showHit(f, h, p, row, at, ba.refused == true) end
	if stopped then M.BossRun.report_block(run, h.r, h.id, h, stopped)
	else
		M.BossRun.report_hit(run, h.r, h.id, h)
		if M.BossObj.struck then M.BossObj.struck(run.boss, M.BossFight.handle(run.fight, h.id)) end -- (its act's argument 9; an attack that lands only)
	end
	local se = tonumber(row.sound) or -1
	if se >= 0 and (not stopped or stopped == "invuln") then
		local c = p:GetPos()
		S.queueFx(f.ent, run, { { "se", se, M.Ring.from_gmod(f.ring, c.x, c.y, c.z) } }, CurTime())
	end
	if share.debug() then L("atk %s on %d row=%d kh2=%d%s", f.name, h.id, h.row or -1, kh2, stopped and " blocked=" .. tostring(stopped) or "") end
end

-- a reaction command's attack that a player owns (his script's attack_strike on itself)
function KH2Sora.MobOwnStrike(f, s)
	local M = share.M
	local p = share.plyOf(f, s.id)
	if not p then return end
	local row = M.BossHits.row(f.def.tables.atkp, s.row, s.sub or 0) or {}
	takeHit(f, p, row, KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil, nil, nil, s.row)
end

-- KH2: the attack windows stand in the Keyblade's half of the command's motion, so it hits whatever it meets, also others than the one whose command it is (FOOTAGE: two Soldiers in
-- one Cyclone). Its sound and spark as a held blade's on a boss (sv_boss.lua allyHit)
local BLADE_FAR = 4000 * 4000 -- u: farther ones are not asked for (ours)
local function ballsFor(f, ent, t) -- where t is hit now, in f's own space (KH cm)
	local M, out = share.M, {}
	local l = KH2Sora.BossBalls(ent)
	local khcm = M.Units.u_to_khcm
	if not l then
		local c, r = Actor.point_at(ent, ent:GetPos()), t.def.mob
		l = { { x = c.x, y = c.y, z = c.z, r = M.Units.khcm_to_u(r.r or 40), h = M.Units.khcm_to_u(r.h or 40) }, place = ent:GetPos() }
	end
	for i, b in ipairs(l) do
		local x, y, z = M.Ring.from_gmod(f.ring, b.x, b.y, b.z)
		out[i] = { x = x, y = y, z = z, r = khcm(b.r), h = b.h and khcm(b.h) or nil }
	end
	return out, l
end
-- p's blow h = { row, sub, pos (boss space), ball } on it, with its sound and spark; l = the balls it is hit on, units
local function blow(f, ent, p, h, l)
	local M = share.M
	local row = M.BossHits.row(f.def.tables.atkp, h.row, h.sub or 0) or {}
	local immune = KH2Sora.MobTakeHit(ent, p, row, KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil, 0, nil, h.ball, h.row)
	if immune or not (h.own or KH2Sora.SoundSrv) then return end
	local c = Vector(M.Ring.to_gmod(f.ring, h.pos[1], h.pos[2], h.pos[3]))
	local spot, yaw, rel, ball
	if KH2Sora.HitContact then spot, yaw, rel, ball = KH2Sora.HitContact(p, "boss", c, ent:GetPos() + ent:OBBMins(), ent:GetPos() + ent:OBBMaxs(), ent, l, h.ball) end
	if h.own then -- the window is the enemy's that he swings (Bat Cry): what it shows, with its sound, is in that enemy's own file, not the Keyblade's (EXE: the
		-- attack's owner; DATA atkp 377, 650 EffectOnHit 2, sound -1; M_EX520.a.us element 4, 205019)
		local o, at = ent:GetPos(), spot or c
		if (row.effect or 0) > 0 then share.S.queueFx(f.ent, f.run, { { "hit", row.effect, ent, at.x - o.x, at.y - o.y, at.z - o.z, yaw or 0, false } }, f.stamp or CurTime()) end
		return
	end
	KH2Sora.SoundSrv.hit(c, row, true, p, h.row, spot, nil, yaw, rel, ball)
end
-- An attack of ply's that its script makes at a place (Samurai's The End: atkp 619, r 450, 50 up and down; DATA its .bdx): every enemy it meets is hit once, this one too.
-- ev = { "pattack", atkp, r, x, y, z[, half height] }, boss space of f, KH cm. A row that is not in its gen: nothing, one line in the log
local PATTACK_H = 50 -- DATA the same script (the only one that makes such an attack)
-- ev.frames: it grows in so many frames from ev.r0, ev.h0 to that size and is over then (EXE, as core/bossrun.lua attacks_age), its maker there or not
local grows = {} -- { f, ply, ev, row, met, t0 }
local function sweep(w, r, tall)
	local M, f, ply, ev = share.M, w.f, w.ply, w.ev
	local id, row, x, y, z = ev[2], w.row, ev[4], ev[5], ev[6]
	local at, from = Vector(M.Ring.to_gmod(f.ring, x, y, z)), ply:GetPos()
	for ent, t in pairs(mobs) do
		if not w.met[ent] and ent:GetPos():DistToSqr(at) < BLADE_FAR and KH2Sora.MobCanHit(ply, ent) then
			local balls, l = ballsFor(f, ent, t)
			for i, b in ipairs(balls) do
				local dx, dy, dz, wide, v = x - b.x, y - b.y, z - b.z, r + b.r, tall + (b.h or b.r)
				if (dx * dx + dz * dz) / (wide * wide) + dy * dy / (v * v) < 1 then
					w.met[ent] = true
					local g = KH2Sora.MobGuards(ent, l)
					if g and MobGuard.stops(g, g.face, { x = from.x - g.at.x, y = from.y - g.at.y }, { x = at.x, y = at.y, z = at.z, r = M.Units.khcm_to_u(r), h = M.Units.khcm_to_u(tall) }, row) then break end
					local mx, my, mz = M.Ring.from_gmod(f.ring, ent:GetPos().x, ent:GetPos().y, ent:GetPos().z) -- (before the blow: it may be gone after it)
					blow(f, ent, ply, { row = id, sub = 0, pos = { x, y, z }, ball = i }, l)
					if w.r then M.BossRun.struck(w.run, w.r, ent == f.ent, mx, my - (t.def.mob.ph or 0), mz) end -- its script hears of it (Samurai: the flash of the duel's blow)
					break
				end
			end
		end
	end
end
local function grow(w)
	local ev = w.ev
	local t = math.floor((CurTime() - w.t0) * 60 + 1e-3)
	if t > ev.frames or not IsValid(w.ply) then return false end
	local s = math.sin(t / ev.frames * math.pi / 2)
	sweep(w, ev.r0 * (1 - s) + ev[3] * s, (ev.h0 or PATTACK_H) * (1 - s) + (ev[7] or PATTACK_H) * s)
	return t < ev.frames
end
hook.Add("Tick", "kh2sora_mobattack", function()
	for i = #grows, 1, -1 do
		local ok, on = pcall(grow, grows[i])
		if not ok then L("ERROR an attack of a script's: %s", tostring(on)) end
		if not (ok and on) then table.remove(grows, i) end
	end
end)
function KH2Sora.MobScriptAttack(f, ply, ev)
	local M, id = share.M, ev[2]
	if not IsValid(ply) then return end
	local row = M.BossHits.row(f.def.tables.atkp, id, 0)
	if not row then return L("ERROR %s has no attack row %s", f.name, tostring(id)) end
	local w = { f = f, ply = ply, ev = ev, row = row, met = {}, t0 = CurTime(), run = f.run, r = ev.handle and f.run.fight.attacks[ev.handle] }
	if ev.frames and ev.frames > 0 and ev.r0 then grows[#grows + 1] = w
	else sweep(w, ev[3], ev[7] or PATTACK_H) end
end
function KH2Sora.MobBlades(f)
	local M, run = share.M, f.run
	local up = M.BossObj.guards and M.BossObj.guards(run.boss)
	if up and up[1] and f.hist[#f.hist] then f.hist[#f.hist].guards = up end
	if not M.BossRun.blade_held(run) then return end
	guardHeld(f)
	local held = M.BossRun.holding(run)
	held = held and share.plyOf(f, held)
	local at = (held or f.ent):GetPos() -- (Rising Sun takes him far from the one it began with)
	for ent, t in pairs(mobs) do
		if KH2Sora.MobUp(ent) and not away(t) and ent:GetPos():DistToSqr(at) < BLADE_FAR then
			local balls, l = ballsFor(f, ent, t)
			for _, h in ipairs(M.BossRun.capture_hits(run, balls, ent)) do
				local p = share.plyOf(f, h.id)
				-- (a guard, Type 2, strikes nobody: guardHeld; but the Soldier's Cyclone, whose 162 did so in 2.0.0: left as it is)
				local guard = f.def.name ~= "soldier" and (M.BossHits.row(f.def.tables.atkp, h.row, h.sub or 0) or {}).type == 2
				if p and not guard and KH2Sora.MobCanHit(p, ent) then blow(f, ent, p, h, l) end
			end
		end
	end
end
