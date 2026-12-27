-- Heartless and Nobodies: every hit on one and by one (plan T4's file; sv_mob.lua runs them and calls these). Loaded after sv_mob.lua.
--   KH2Sora.MobCanHit(ply, ent), KH2Sora.MobTakeHit(ent, ply, row, attack, kh2, boost, ball, atkp) -> immune | nil     what BossCanHit / BossTakeHit answer for it
--   KH2Sora.MobUp(ent) -> bool        it is there and not beaten, now: sh_target.lua IsDead (somebody may have killed it a moment ago, in the same tick)
--   KH2Sora.MobHurt(ent, dmginfo)     GMod's own damage (guns, explosions)     KH2Sora.MobHp(damage) -> KH2 HP it takes
--   KH2Sora.MobCatch(ent, row, swirl, centre)     the hit that just landed was a whirl (reaction 5: Magnet, Magnet Burst, Master Form) by this atkp row, whose ks1 / ks2 are
--       the hold radii: it is drawn to centre() (a place, u) in KH2's own motion until centre() is nil. Nothing if a reaction pattern of its own forbids it
--   KH2Sora.MobAttack(f, h)           its attack h (core/mobrun.lua hits) on a player     KH2Sora.MobOwnStrike(f, s)     a reaction command's blow that a player owns
--   KH2Sora.MobNear(ply, list) -> list     (sv_boss.lua BossNear asks it) with the enemies near him whose body a motion has drawn away from their place
--   KH2Sora.MobBlades(f)              after each of its KH2 frames: the Keyblade of whom it holds (Cyclone, Wind Dance: gen captures[slot].blade) hits every enemy it meets
-- f = KH2Sora.MobFight's record; f.killer = the player who beat it | nil
if not SERVER then return end
KH2Sora = KH2Sora or {}
local Difficulty = include("kh2sora/core/difficulty.lua")
local Actor = include("kh2sora/core/actor.lua")
local React, Strike = include("kh2sora/core/react.lua"), include("kh2sora/core/strike.lua")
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
local function strike(f, ply, dmg, row, o)
	local M = share.M
	if IsValid(ply) then f.ply[ply:UserID()] = ply end
	if M.MobRun.hit(f.mob, IsValid(ply) and ply:UserID() or nil, dmg, row, o) then
		f.killer = IsValid(ply) and ply or nil
		if share.debug() then L("beaten %s by=%d", f.name, IsValid(ply) and ply:UserID() or 0) end
	end
end
-- a player's Keyblade, spell, Limit: sv_boss.lua takeHit's sum with Sora's own numbers of every day, then KH2's difficulty, then his Boosts (EXE)
local function takeHit(f, ply, row, attack, boost, ball, atkp)
	local M, run = share.M, f.run
	f.reacts = 0
	if away(f) then return true end -- (its own command's blow)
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
-- Not modelled: none of our four's scripts says "this hit is done with" (syscall 2,15). An enemy that flies by nature is let go into the air (EXE): none of the four
local CATCH = { 20, 21 }
local FREE_SLOT, FREE_BLEND = 4, 8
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
	if f.reacts ~= 5 or not at then return end
	local dx, _, dz = toward(f, at)
	local lo, hi = row.ks1 or 0, row.ks2 or 0
	o.attach, o.attach_local = nil, nil -- (EXE: EXE)
	local away = o.dirv[1] * dx + o.dirv[3] * dz <= 0 -- (the hit goes the other way than d)
	o.late = true
	M.BossObj.motion_start(o, CATCH[away and 2 or 1], 0, 0)
	o.late = nil
	M.BossObj.fly(o, 0, 0, 0, 0, 1)
	f.caught = { hold = lo + (hi - lo) * math.random(), swirl = swirl or 0, centre = centre, away = away, fly = o.flying }
	whirls[f] = true
	whirl(f, at)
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
	M.BossObj.sysjump(o, math.random() * M.Params.catchPop.value)
	M.BossObj.motion_change(o, FREE_SLOT, FREE_BLEND)
end
hook.Add("Tick", "kh2sora_mobhit", function()
	for f in pairs(whirls) do
		if mobs[f.ent] == f and f.caught then share.guarded(f.ent, keep, f) end
		if mobs[f.ent] ~= f or not f.caught then whirls[f] = nil end
	end
end)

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
-- its attack on a player: sv_boss.lua hurt's way with his everyday Defense, no armour (D-MOB-6), and KH2's difficulty
function KH2Sora.MobAttack(f, h)
	local M, S = share.M, share.S
	local p, run = share.plyOf(f, h.id), f.run
	-- (what changed since the tick began: he is beaten, or a boss's ring closed round him, or he has just won against one)
	if not p or not p:Alive() or KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0 or KH2Sora.MobSpares(p) then return end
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
	local ba = M.BossHits.bracket(f.ent, row, at)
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
	if stopped then M.BossRun.report_block(run, h.r, h.id, h, stopped) else M.BossRun.report_hit(run, h.r, h.id, h) end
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
function KH2Sora.MobBlades(f)
	local M, run = share.M, f.run
	if not M.BossRun.blade_held(run) then return end
	local at = f.ent:GetPos()
	for ent, t in pairs(mobs) do
		if KH2Sora.MobUp(ent) and not away(t) and ent:GetPos():DistToSqr(at) < BLADE_FAR then
			local balls, l = ballsFor(f, ent, t)
			for _, h in ipairs(M.BossRun.capture_hits(run, balls, ent)) do
				local p = share.plyOf(f, h.id)
				if p and KH2Sora.MobCanHit(p, ent) then
					local row = M.BossHits.row(f.def.tables.atkp, h.row, h.sub or 0) or {}
					local immune = KH2Sora.MobTakeHit(ent, p, row, KH2Sora.HeldAttack and KH2Sora.HeldAttack(p) or nil, 0, nil, h.ball, h.row)
					if not immune and KH2Sora.SoundSrv then
						local c = Vector(M.Ring.to_gmod(f.ring, h.pos[1], h.pos[2], h.pos[3]))
						local spot, yaw, rel, ball
						if KH2Sora.HitContact then spot, yaw, rel, ball = KH2Sora.HitContact(p, "boss", c, ent:GetPos() + ent:OBBMins(), ent:GetPos() + ent:OBBMaxs(), ent, l, h.ball) end
						KH2Sora.SoundSrv.hit(c, row, true, p, h.row, spot, nil, yaw, rel, ball)
					end
				end
			end
		end
	end
end
